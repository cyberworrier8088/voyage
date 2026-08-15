# frozen_string_literal: true

# A name an account used to answer to.
#
# Written on every rename and never deleted, which is what keeps a link
# somebody has already shared working: /u/old-name redirects to the current
# one instead of 404ing, and nobody else can pick the name up afterwards and
# inherit the traffic.
class FormerUsername < ApplicationRecord
  belongs_to :user

  validates :username, presence: true, uniqueness: true

  # Same reasoning as the ledger: this is a record of something that happened.
  def readonly? = persisted?
end
