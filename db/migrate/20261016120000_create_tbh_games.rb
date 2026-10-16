# frozen_string_literal: true

class CreateTbhGames < ActiveRecord::Migration[8.1]
  def change
    create_table :tbh_games do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.float :bank, null: false, default: 0
      t.float :lifetime, null: false, default: 0
      t.bigint :manual_clicks, null: false, default: 0
      t.integer :prestige, null: false, default: 0
      t.jsonb :producers, null: false, default: {}
      t.jsonb :upgrades, null: false, default: []
      t.datetime :synced_at
      t.timestamps
    end
    add_index :tbh_games, :lifetime, order: :desc
  end
end
