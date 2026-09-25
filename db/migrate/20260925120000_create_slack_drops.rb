# frozen_string_literal: true

class CreateSlackDrops < ActiveRecord::Migration[8.1]
  def change
    create_table :slack_huddles do |t|
      t.string :channel_id, null: false
      t.string :room_id, null: false, index: { unique: true }
      t.string :thread_ts, null: false
      t.jsonb :participants, null: false, default: {}
      t.datetime :next_drop_at
      t.datetime :ended_at
      t.timestamps
    end

    create_table :slack_drops do |t|
      t.integer :kind, null: false
      t.references :slack_huddle, foreign_key: true
      t.string :channel_id, null: false
      t.string :thread_ts
      t.string :message_ts
      t.text :text
      t.integer :coins, null: false
      t.references :claimed_by, foreign_key: { to_table: :users }
      t.datetime :claimed_at
      t.timestamps
    end

    add_column :users, :slack_drops_disabled_at, :datetime

    add_column :settings, :slack_messages_since_drop, :integer, null: false, default: 0
    add_column :settings, :slack_messages_until_drop, :integer, null: false, default: 300
  end
end
