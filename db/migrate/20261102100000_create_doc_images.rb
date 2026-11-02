# frozen_string_literal: true

class CreateDocImages < ActiveRecord::Migration[8.1]
  def change
    create_table :doc_images do |t|
      t.string :name, null: false
      t.timestamps
    end
    add_index :doc_images, :name, unique: true
  end
end
