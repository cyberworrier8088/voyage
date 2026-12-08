# frozen_string_literal: true

class CreateDevlogDrafts < ActiveRecord::Migration[8.1]
  def change
    create_table :devlog_drafts do |t|
      t.references :project, null: false, foreign_key: true, index: { unique: true }
      t.text :body
      t.string :link
      t.timestamps
    end
  end
end
