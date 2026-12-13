class CreateReviewPayouts < ActiveRecord::Migration[8.1]
  def change
    create_table :review_payouts do |t|
      t.references :reviewer, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.references :project, null: false, foreign_key: { on_delete: :cascade }
      t.references :project_event, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :ship_snapshot, foreign_key: { on_delete: :nullify }
      t.references :hour_review, foreign_key: { on_delete: :nullify }
      t.integer :verdict, null: false
      t.integer :devlog_count, null: false, default: 0
      t.integer :seconds, null: false, default: 0
      t.boolean :base_only, null: false, default: false
      t.integer :cents, null: false
      t.datetime :released_at
      t.integer :spot_check, null: false, default: 0
      t.references :spot_checked_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :spot_checked_at
      t.datetime :voided_at
      t.string :void_reason
      t.datetime :paid_at
      t.references :paid_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :review_payouts, [ :reviewer_id, :paid_at ]
  end
end
