class Actor < ApplicationRecord
  has_many :push_events, dependent: :restrict_with_exception

  validates :github_id, presence: true, uniqueness: true
  validates :login, presence: true
end
