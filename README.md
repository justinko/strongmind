# README

This README would normally document whatever steps are necessary to get the
application up and running.

Things you may want to cover:

* Ruby version

* System dependencies

* Configuration

* Database creation

* Database initialization

* How to run the test suite

* Services (job queues, cache servers, search engines, etc.)

* Deployment instructions

* ...

## Data model (push events)

`push_events` stores each GitHub `PushEvent` with:

- **`raw_payload`** — full `event.to_h` from Octokit (JSONB) for audit and debugging.
- **Structured columns** (queryable without JSON parsing), mapped from the API:
  - `repo_id` — `repo.id`
  - `push_id` — `payload.push_id`
  - `ref` — `payload.ref`
  - `head` — `payload.head` (commit SHA)
  - `before_sha` — `payload.before` (prior commit SHA; column name avoids Ruby keyword `before`)

`github_event_id` is the GitHub event id string and remains the natural unique key for idempotent ingestion.
