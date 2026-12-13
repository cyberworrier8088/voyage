# frozen_string_literal: true

class AddLapseIdsToDevlogDrafts < ActiveRecord::Migration[8.1]
  def change
    add_column :devlog_drafts, :lapse_ids, :string, array: true, default: [], null: false
  end
end
