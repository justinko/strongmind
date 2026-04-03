class PushEvent < ApplicationRecord
  validates :github_event_id, presence: true, uniqueness: true
  validates :repo_id, :push_id, :ref, :head, :before_sha, presence: true
end
