# frozen_string_literal: true

class CreateFishCatches < ActiveRecord::Migration[8.1]
  def change
    create_table :fish_catches do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :species, null: false
      t.integer :weight_grams, null: false
      t.boolean :perfect, null: false, default: false
      t.uuid :cast_id, null: false, index: { unique: true }
      t.timestamps
    end
    add_index :fish_catches, %i[user_id species weight_grams]
  end
end
