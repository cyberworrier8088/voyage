class AddReviewClaimsAndSkips < ActiveRecord::Migration[8.1]
  def change
    add_reference :projects, :claimed_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: true
    add_column :projects, :claimed_until, :datetime

    create_table :review_skips do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :project, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :skipped_until, null: false
      t.timestamps
    end
    add_index :review_skips, [ :user_id, :project_id ], unique: true
  end
end
