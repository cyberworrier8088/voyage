# frozen_string_literal: true

# An admin sending an approved round back to its reviewer: the approval
# stands, only the justification needs rewriting. Resolution patches the
# Airtable row.
class CreateReviewReturns < ActiveRecord::Migration[8.1]
  def change
    create_table :review_returns do |t|
      t.references :hour_review, null: false, foreign_key: true
      t.references :requested_by, null: false, foreign_key: { to_table: :users }
      t.text :reason, null: false
      t.text :corrected_justification
      t.datetime :resolved_at
      t.timestamps
    end

    add_index :review_returns, :hour_review_id, unique: true,
              where: "resolved_at IS NULL", name: "index_review_returns_one_open_per_review"
  end
end
