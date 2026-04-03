require "test_helper"

class EventIngesterTest < ActiveSupport::TestCase
  setup do
    WebMock.disable_net_connect!(allow_localhost: true)
  end

  test "ingest persists only PushEvents from the public events response" do
    stub_github_events(
      [
        sample_event("111", "PushEvent"),
        sample_event("222", "PushEvent"),
        sample_event("333", "IssuesEvent")
      ]
    )

    assert_difference("PushEvent.count", 2) do
      EventIngester.new.ingest
    end

    assert_equal %w[111 222].to_set, PushEvent.pluck(:github_event_id).to_set

    first = PushEvent.find_by!(github_event_id: "111")
    assert_equal 9111, first.repo_id
    assert_equal 100_111, first.push_id
    assert_equal "refs/heads/main", first.ref
    assert_equal "111".rjust(40, "0"), first.head
    assert_equal "111".rjust(40, "0").reverse, first.before_sha

    second = PushEvent.find_by!(github_event_id: "222")
    assert_equal 9222, second.repo_id
    assert_equal 100_222, second.push_id
  end

  test "ingest skips PushEvents that already exist" do
    PushEvent.create!(
      github_event_id: "dup-1",
      raw_payload: { "id" => "dup-1", "type" => "PushEvent" },
      repo_id: 9999,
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

  def sample_event(github_id, event_type)
    padded_head = github_id.to_s.rjust(40, "0")

    {
      "id" => github_id,
      "type" => event_type,
      "actor" => { "id" => 1, "login" => "user" },
      "repo" => { "id" => 9000 + github_id.to_i, "name" => "owner/repo" },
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
