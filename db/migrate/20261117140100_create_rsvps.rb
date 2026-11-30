# frozen_string_literal: true

class CreateRsvps < ActiveRecord::Migration[8.1]
  def change
    create_table :rsvps do |t|
      t.string :email, null: false, index: { unique: true }
      t.jsonb :avatar_parts, default: {}, null: false
      t.timestamps
    end
  end
end
