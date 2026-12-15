# frozen_string_literal: true

class AddClicksClaimedAtToTbhGames < ActiveRecord::Migration[8.1]
  def change
    add_column :tbh_games, :clicks_claimed_at, :datetime
  end
end
