# frozen_string_literal: true

# One chat bubble on the home map, from its first letter until it ended. `body` is the last text;
# `shown` holds every earlier version other members saw before it was shortened or replaced.
class MapChatMessage < ApplicationRecord
  belongs_to :user
end
