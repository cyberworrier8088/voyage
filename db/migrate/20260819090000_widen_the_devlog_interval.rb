# frozen_string_literal: true

# Eight hours between devlogs rather than seven, and a second walkthrough flag.
#
# The interval is a setting, so the default is only what a fresh install starts
# on. The row every environment already has is moved too, since a default is
# not retroactive and the one live row is the only one anybody reads.
class WidenTheDevlogInterval < ActiveRecord::Migration[8.1]
  def up
    change_column_default :settings, :devlog_interval_seconds, from: 25_200, to: 28_800
    execute "UPDATE settings SET devlog_interval_seconds = 28800 WHERE devlog_interval_seconds = 25200"

    add_column :users, :devlog_tour_seen_at, :datetime
  end

  def down
    change_column_default :settings, :devlog_interval_seconds, from: 28_800, to: 25_200
    execute "UPDATE settings SET devlog_interval_seconds = 25200 WHERE devlog_interval_seconds = 28800"

    remove_column :users, :devlog_tour_seen_at
  end
end
