# frozen_string_literal: true

class AddHackatimeNudgedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :hackatime_nudged_at, :datetime
  end
end
