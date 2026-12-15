# frozen_string_literal: true

class AddIslandTourSeenAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :island_tour_seen_at, :datetime
  end
end
