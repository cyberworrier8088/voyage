# frozen_string_literal: true

# The stretch of tracked time one devlog is written about. Stamped when it is
# written, so a page of them costs no extra queries and a later devlog cannot
# change what an earlier one covered.
class AddCoveredSecondsToDevlogs < ActiveRecord::Migration[8.1]
  def up
    add_column :devlogs, :covered_seconds, :integer, default: 0, null: false

    # Backfill from the running totals already on the rows: each devlog covers
    # everything logged since the one the same person wrote before it.
    Devlog.reset_column_information
    Devlog.order(:user_id, :seconds_at, :id).group_by(&:user_id).each_value do |devlogs|
      previous = 0
      devlogs.each do |devlog|
        devlog.update_columns(covered_seconds: [ devlog.seconds_at - previous, 0 ].max)
        previous = devlog.seconds_at
      end
    end
  end

  def down
    remove_column :devlogs, :covered_seconds
  end
end
