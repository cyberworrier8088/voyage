# frozen_string_literal: true

class CreateArcadeRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :arcade_runs do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :game, null: false
      t.string :variant
      t.uuid :run_id, null: false, index: { unique: true }
      t.integer :score, null: false
      t.integer :moves, null: false
      t.boolean :won, null: false
      t.integer :duration_ms, null: false
      t.datetime :created_at, null: false
    end
    add_index :arcade_runs, [ :user_id, :game, :score ]
  end
end
