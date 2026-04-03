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

## Data model

### `actors`

One row per GitHub user seen in ingested events. `github_id` is the GitHub user id (unique). `raw_payload` is the JSON from `GET /users/:login` (Octokit `client.user(login)`).

### `repositories`

One row per GitHub repository seen in ingested events. `github_id` is the GitHub repository id (unique). `name` stores the full name (`owner/repo`) from the enriched repo. `raw_payload` is the JSON from `GET /repositories/:id` (Octokit `client.repository(id)`).

New actors and repositories trigger a single API fetch each; repeats in the same or later runs reuse rows and skip extra HTTP calls.

### `push_events`

Each row is one GitHub `PushEvent` with:

- **`raw_payload`** — full `event.to_h` from Octokit (JSONB) for audit and debugging.
- **`actor_id` / `repository_id`** — foreign keys to enriched `actors` and `repositories`.
- **Structured columns** (queryable without JSON parsing), mapped from the event payload:
  - `push_id` — `payload.push_id`
  - `ref` — `payload.ref`
  - `head` — `payload.head` (commit SHA)
  - `before_sha` — `payload.before` (prior commit SHA; column name avoids Ruby keyword `before`)

`github_event_id` is the GitHub event id string and remains the natural unique key for idempotent ingestion.
