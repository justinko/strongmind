class PushEvent < ApplicationRecord
  validates :github_event_id, presence: true, uniqueness: true
end
