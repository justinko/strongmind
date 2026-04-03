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
  end

  test "ingest skips PushEvents that already exist" do
    PushEvent.create!(
      github_event_id: "dup-1",
      raw_payload: { "id" => "dup-1", "type" => "PushEvent" }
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
    {
      "id" => github_id,
      "type" => event_type,
      "actor" => { "id" => 1, "login" => "user" },
      "repo" => { "id" => 1, "name" => "repo" },
      "payload" => {},
      "public" => true,
      "created_at" => "2024-01-01T00:00:00Z"
    }
  end
end
