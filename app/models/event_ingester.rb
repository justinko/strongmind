class EventIngester
  def initialize
    @client = Octokit::Client.new(per_page: 100)
  end

  def ingest
    Rails.logger.info("EventIngester: starting ingestion")
    begin
      all_events = @client.public_events
    rescue Octokit::TooManyRequests => error
      warn_rate_limit(error)
      return
    end
    events = all_events.select { |github_event| github_event.type == "PushEvent" }
                       .map { |github_event| Event.new(github_event, client: @client) }

    imported = 0
    skipped = 0
    failed = 0

    events.each do |event|
      if event.import!
        imported += 1
        Rails.logger.debug { "EventIngester: stored push event id=#{event.id}" }
      else
        skipped += 1
      end
    rescue ActiveRecord::RecordNotUnique
      skipped += 1
    rescue Octokit::TooManyRequests => error
      failed += 1
      warn_rate_limit(error)
      break
    rescue StandardError => error
      failed += 1
      Rails.logger.warn("EventIngester: failed to process event id=#{event.id}: #{error.message}")
    end

    Rails.logger.info(
      "EventIngester: ingest complete — #{imported} imported, #{skipped} skipped, #{failed} failed " \
      "(#{events.size} PushEvents in batch, #{all_events.size} total events fetched) " \
      "[rate limit remaining: #{@client.last_response ? @client.rate_limit.remaining : "n/a"}]"
    )
  end

  private

  def warn_rate_limit(error)
    Rails.logger.warn(
      "EventIngester: rate limit reached (resets at #{error.context.resets_at.utc}), aborting"
    )
  end

  class Event
    delegate :actor, :repo, :payload, to: :github_event
    delegate :push_id, :ref, :head, to: :payload

    attr_reader :github_event

    def initialize(github_event, client:)
      @github_event = github_event
      @client = client
    end

    def id
      github_event.id.to_s
    end

    def before_sha
      payload.before
    end

    def import!
      record = PushEvent.find_or_initialize_by(github_event_id: id)
      return false unless record.new_record?

      record.actor = find_or_create_actor
      record.repository = find_or_create_repository
      record.raw_payload = github_event.to_h
      record.push_id = push_id
      record.ref = ref
      record.head = head
      record.before_sha = before_sha
      record.save!
    end

    private

    def find_or_create_actor
      Actor.find_or_create_by!(github_id: actor.id) do |new_actor|
        enriched = @client.user(actor.login)
        new_actor.login = actor.login
        new_actor.raw_payload = enriched.to_h
      end
    end

    def find_or_create_repository
      Repository.find_or_create_by!(github_id: repo.id) do |repository|
        enriched = @client.repository(repo.id)
        repository.name = enriched.full_name || enriched.name
        repository.raw_payload = enriched.to_h
      end
    end
  end
end
