# frozen_string_literal: true

class CreateMapChatMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :map_chat_messages do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :body, limit: 60, null: false
      t.string :shown, array: true, default: [], null: false
      t.datetime :started_at, null: false
      t.datetime :ended_at, null: false, index: true
      t.index [ :user_id, :started_at ]
    end
  end
end
