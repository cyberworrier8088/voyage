# frozen_string_literal: true

# A report only lists the boat for staff. It never hides the boat, so a group can't take one down.
class MessageBoatReport < ApplicationRecord
  belongs_to :message_boat
  belongs_to :user
end
