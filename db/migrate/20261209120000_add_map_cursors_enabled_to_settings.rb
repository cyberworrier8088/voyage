# frozen_string_literal: true

class AddMapCursorsEnabledToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :map_cursors_enabled, :boolean, default: true, null: false
  end
end
