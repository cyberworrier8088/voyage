# frozen_string_literal: true

class CreateCircuits < ActiveRecord::Migration[8.1]
  def change
    create_table :circuits do |t|
      t.string :name, null: false
      t.string :join_code, null: false, index: { unique: true }
      t.integer :current_streak, null: false, default: 0
      t.integer :best_streak, null: false, default: 0
      t.integer :completed_weeks_count, null: false, default: 0
      t.datetime :dissolved_at
      t.timestamps
    end

    create_table :circuit_memberships do |t|
      t.references :circuit, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.datetime :joined_at, null: false
      t.datetime :left_at
      t.timestamps
    end
    # A person is in at most one circuit at a time; rows they have left stay as history.
    add_index :circuit_memberships, :user_id, unique: true, where: "left_at IS NULL",
              name: "index_circuit_memberships_one_active_per_user"

    create_table :circuit_invitations do |t|
      t.references :circuit, null: false, foreign_key: true
      t.references :inviter, null: false, foreign_key: { to_table: :users }
      t.references :invitee, null: false, foreign_key: { to_table: :users }
      t.integer :status, null: false, default: 0
      t.datetime :expires_at, null: false
      t.timestamps
    end
    add_index :circuit_invitations, [ :circuit_id, :invitee_id ], unique: true, where: "status = 0",
              name: "index_circuit_invitations_one_pending_per_invitee"

    create_table :circuit_weeks do |t|
      t.references :circuit, null: false, foreign_key: true
      t.date :starts_on, null: false
      t.integer :status, null: false, default: 0
      t.integer :coins_per_member, null: false, default: 0
      t.datetime :settled_at
      t.timestamps
    end
    add_index :circuit_weeks, [ :circuit_id, :starts_on ], unique: true

    create_table :circuit_week_members do |t|
      t.references :circuit_week, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :logged_seconds, null: false, default: 0
      t.integer :approved_seconds, null: false, default: 0
      t.jsonb :breakdown, null: false, default: []
      t.datetime :logged_at
      t.datetime :approved_at
      t.datetime :left_at
      t.datetime :refreshed_at
      t.timestamps
    end
    add_index :circuit_week_members, [ :circuit_week_id, :user_id ], unique: true

    add_column :settings, :circuit_coins_per_member, :integer, null: false, default: 5
    add_column :settings, :circuit_threshold_seconds, :integer, null: false, default: 18_000
  end
end
