class EventIngester
  def ingest
    events = Octokit::Client.new(per_page: 100, auto_paginate: true).public_events
    push_events = events.select { |event| event.type == "PushEvent" }

    imported = 0
    skipped = 0

    push_events.each do |event|
      record = PushEvent.find_or_initialize_by(github_event_id: event.id.to_s)
      if record.new_record?
        record.raw_payload = event.to_h
        record.repo_id = event.repo.id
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
end
