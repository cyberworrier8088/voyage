# frozen_string_literal: true

class QueueLoopsEvents < ActiveRecord::Migration[8.1]
  def up
    add_column :loops_events, :pushed_at, :datetime
    execute "UPDATE loops_events SET occurred_at = date_trunc('second', occurred_at)"
    execute "UPDATE loops_events SET pushed_at = occurred_at"

    remove_index :loops_events, %i[user_id key]
    add_index :loops_events, %i[user_id key occurred_at], unique: true
  end

  def down
    execute <<~SQL.squish
      DELETE FROM loops_events older USING loops_events newer
      WHERE older.user_id = newer.user_id AND older.key = newer.key AND older.occurred_at < newer.occurred_at
    SQL

    remove_index :loops_events, %i[user_id key occurred_at]
    add_index :loops_events, %i[user_id key], unique: true
    remove_column :loops_events, :pushed_at
  end
end
