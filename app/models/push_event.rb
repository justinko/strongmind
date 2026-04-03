class PushEvent < ApplicationRecord
  belongs_to :actor
  belongs_to :repository

  validates :github_event_id, presence: true, uniqueness: true
  validates :push_id, :ref, :head, :before_sha, presence: true
end
