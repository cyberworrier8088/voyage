# frozen_string_literal: true

class CreateArcadePlays < ActiveRecord::Migration[8.1]
  def change
    create_table :arcade_plays do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.uuid :run_id, null: false, index: { unique: true }
      t.string :game, null: false
      t.string :variant
      t.integer :draws, array: true, null: false, default: []
      t.jsonb :moves, null: false, default: []
      t.jsonb :steps, null: false, default: []
      t.boolean :paid, null: false, default: false
      t.date :day, null: false
      t.datetime :finished_at
      t.timestamps
    end
    add_index :arcade_plays, [ :user_id, :game, :day ], where: "paid"
    add_index :arcade_plays, :created_at
  end
end
