class EventIngester
  def ingest
    client = Octokit::Client.new(per_page: 100, auto_paginate: true)
    events = client.public_events
    push_events = events.select { |event| event.type == "PushEvent" }

    imported = 0
    skipped = 0

    push_events.each do |event|
      record = PushEvent.find_or_initialize_by(github_event_id: event.id.to_s)
      if record.new_record?
        actor = find_or_create_actor(client, event)
        repository = find_or_create_repository(client, event)
        record.raw_payload = event.to_h
        record.actor = actor
        record.repository = repository
        record.push_id = event.payload.push_id
        record.ref = event.payload.ref
        record.head = event.payload.head
        record.before_sha = event.payload.before
        record.save!
        imported += 1
        Rails.logger.debug { "EventIngester: stored push event id=#{event.id}" }
      else
        skipped += 1
      end
    end

    Rails.logger.info(
      "EventIngester: ingest complete — #{imported} new push events, #{skipped} duplicates skipped " \
      "(#{push_events.size} PushEvents in this batch, #{events.size} total events fetched)"
    )
  end

  private

  def find_or_create_actor(client, event)
    Actor.find_or_create_by!(github_id: event.actor.id) do |actor|
      enriched = client.user(event.actor.login)
      actor.login = event.actor.login
      actor.raw_payload = enriched.to_h
    end
  end

  def find_or_create_repository(client, event)
    Repository.find_or_create_by!(github_id: event.repo.id) do |repository|
      enriched = client.repository(event.repo.id)
      repository.name = enriched.full_name || enriched.name
      repository.raw_payload = enriched.to_h
    end
  end
end
