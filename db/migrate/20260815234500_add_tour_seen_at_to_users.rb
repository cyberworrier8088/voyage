# frozen_string_literal: true

# When somebody was walked round the home screen, so it happens once.
#
# A column and not localStorage, unlike the patch-notes dot: "have you been
# shown how this works" is a fact about a person, not about a browser, and
# somebody who signs in on a phone after doing it on a laptop has been shown.
class AddTourSeenAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :tour_seen_at, :datetime
  end
end
