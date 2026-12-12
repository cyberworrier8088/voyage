# frozen_string_literal: true

class AddLinkedSecondsToActivityDays < ActiveRecord::Migration[8.1]
  def change
    add_column :activity_days, :linked_seconds, :integer
  end
end
