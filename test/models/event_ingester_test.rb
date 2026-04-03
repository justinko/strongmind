require "test_helper"

class EventIngesterTest < ActiveSupport::TestCase
  setup do
    WebMock.disable_net_connect!(allow_localhost: true)
  end

  test "ingest persists only PushEvents and enriches actor and repository" do
    stub_github_events(
      [
        sample_event("111", "PushEvent"),
        sample_event("222", "PushEvent"),
        sample_event("333", "IssuesEvent")
      ]
    )
    stub_user_enrichment("user")
    stub_repository_enrichment(9111, "owner/repo111")
    stub_repository_enrichment(9222, "owner/repo222")

    assert_difference("PushEvent.count", 2) do
      EventIngester.new.ingest
    end

    assert_equal %w[111 222].to_set, PushEvent.pluck(:github_event_id).to_set

    first = PushEvent.find_by!(github_event_id: "111")
    assert_equal 1, first.actor.github_id
    assert_equal "user", first.actor.login
    assert_equal "user", first.actor.raw_payload["login"]
    assert_equal 9111, first.repository.github_id
    assert_equal "owner/repo111", first.repository.name
    assert_equal "owner/repo111", first.repository.raw_payload["full_name"]

    assert_equal 100_111, first.push_id
    assert_equal "refs/heads/main", first.ref
    assert_equal "111".rjust(40, "0"), first.head
    assert_equal "111".rjust(40, "0").reverse, first.before_sha

    second = PushEvent.find_by!(github_event_id: "222")
    assert_equal 9222, second.repository.github_id
    assert_equal first.actor_id, second.actor_id
  end

  test "ingest skips PushEvents that already exist" do
    actor = Actor.create!(github_id: 1, login: "user", raw_payload: {})
    repository = Repository.create!(github_id: 9000, name: "owner/existing", raw_payload: {})

    PushEvent.create!(
      github_event_id: "dup-1",
      raw_payload: { "id" => "dup-1", "type" => "PushEvent" },
      actor: actor,
      repository: repository,
      push_id: 199_999,
      ref: "refs/heads/existing",
      head: "c" * 40,
      before_sha: "d" * 40
    )

    stub_github_events([ sample_event("dup-1", "PushEvent") ])

    assert_no_difference("PushEvent.count") do
      EventIngester.new.ingest
    end
  end

  test "ingest continues after per-event enrichment failure" do
    stub_github_events(
      [
        sample_event("111", "PushEvent", actor: { "id" => 1, "login" => "baduser" }, repository: { "id" => 9111, "name" => "owner/r1" }),
        sample_event("222", "PushEvent", actor: { "id" => 2, "login" => "gooduser" }, repository: { "id" => 9222, "name" => "owner/r2" })
      ]
    )
    stub_request(:get, "https://api.github.com/users/baduser")
      .to_return(status: 404, headers: { "Content-Type" => "application/json" }, body: "{}")
    stub_user_enrichment("gooduser")
    stub_repository_enrichment(9222, "owner/repo222")

    assert_difference("PushEvent.count", 1) do
      EventIngester.new.ingest
    end

    assert_equal "222", PushEvent.pick(:github_event_id)
  end

  test "ingest aborts batch when rate limit is hit during enrichment" do
    stub_github_events(
      [
        sample_event("111", "PushEvent", actor: { "id" => 1, "login" => "ratelimited" }, repository: { "id" => 9111, "name" => "owner/r1" }),
        sample_event("222", "PushEvent", actor: { "id" => 2, "login" => "gooduser" }, repository: { "id" => 9222, "name" => "owner/r2" })
      ]
    )
    stub_request(:get, "https://api.github.com/users/ratelimited")
      .to_return(
        status: 403,
        headers: {
          "Content-Type" => "application/json",
          "X-RateLimit-Reset" => (Time.now.to_i + 3600).to_s
        },
        body: { message: "API rate limit exceeded" }.to_json
      )

    assert_no_difference("PushEvent.count") do
      EventIngester.new.ingest
    end
  end

  test "ingest aborts when rate limit is hit fetching events" do
    stub_request(:get, "https://api.github.com/events")
      .with(query: { "per_page" => "100" })
      .to_return(
        status: 403,
        headers: {
          "Content-Type" => "application/json",
          "X-RateLimit-Reset" => (Time.now.to_i + 3600).to_s
        },
        body: { message: "API rate limit exceeded" }.to_json
      )

    assert_no_difference("PushEvent.count") do
      EventIngester.new.ingest
    end
  end

  test "ingest calls actor and repository APIs once per unique id in a batch" do
    shared_actor = { "id" => 50, "login" => "alice" }
    shared_repo = { "id" => 4242, "name" => "stub" }

    stub_github_events(
      [
        sample_event("111", "PushEvent", actor: shared_actor, repository: shared_repo),
        sample_event("222", "PushEvent", actor: shared_actor, repository: shared_repo)
      ]
    )

    user_request = stub_user_enrichment("alice")
    repo_request = stub_repository_enrichment(4242, "owner/shared")

    EventIngester.new.ingest

    assert_equal 2, PushEvent.count
    assert_equal 1, Actor.count
    assert_equal 1, Repository.count
    assert_requested user_request, times: 1
    assert_requested repo_request, times: 1
  end

  private

  def stub_github_events(events)
    stub_request(:get, "https://api.github.com/events")
      .with(query: { "per_page" => "100" })
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: events.to_json
      )
  end

  def stub_user_enrichment(login)
    stub_request(:get, "https://api.github.com/users/#{login}")
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          id: login == "alice" ? 50 : 1,
          login: login,
          name: "Test User",
          type: "User"
        }.to_json
      )
  end

  def stub_repository_enrichment(github_id, full_name)
    stub_request(:get, "https://api.github.com/repositories/#{github_id}")
      .to_return(
        status: 200,
        headers: { "Content-Type" => "application/json" },
        body: {
          id: github_id,
          full_name: full_name,
          name: full_name.split("/").last
        }.to_json
      )
  end

  def sample_event(github_id, event_type, actor: nil, repository: nil)
    padded_head = github_id.to_s.rjust(40, "0")
    actor ||= { "id" => 1, "login" => "user" }
    repository ||= { "id" => 9000 + github_id.to_i, "name" => "owner/repo" }

    {
      "id" => github_id,
      "type" => event_type,
      "actor" => actor,
      "repo" => repository,
      "payload" => if event_type == "PushEvent"
                     {
                       "push_id" => 100_000 + github_id.to_i,
                       "ref" => "refs/heads/main",
                       "head" => padded_head,
                       "before" => padded_head.reverse
                     }
                   else
                     {}
                   end,
      "public" => true,
      "created_at" => "2024-01-01T00:00:00Z"
    }
  end
end
