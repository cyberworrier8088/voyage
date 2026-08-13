# frozen_string_literal: true

# The paper trail. One row per thing that happened to a submission: shipped,
# commented on, edited, approved, rejected.
#
# Append-only, and deliberately not a set of columns on `projects`. A
# `reviewed_by` / `reviewed_at` / `feedback` triple on the project itself can
# only ever remember the last review, which is exactly the history a
# participant coming back from a rejection, and the second reviewer picking the
# project up, both need to see.
#
# No `updated_at`: an audit row that can be quietly rewritten is not an audit
# row. ProjectEvent enforces that in Ruby too (`readonly?`).
class CreateProjectEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :project_events do |t|
      t.references :project, null: false, foreign_key: true
      # Nullable, and `on_delete: :nullify` rather than cascade: a reviewer
      # leaving the program must not take their decisions out of the record.
      # The entry survives them and renders as "a departed reviewer".
      t.references :actor, null: true, foreign_key: { to_table: :users, on_delete: :nullify }

      t.integer :kind, null: false
      t.integer :visibility, null: false, default: 0
      t.text :body
      # Structured payload for entries whose meaning is not a sentence: an
      # edit's field-by-field before and after.
      t.json :details

      t.datetime :created_at, null: false
    end

    # The timeline is always "this project, oldest first", so the index carries
    # the sort as well as the filter.
    add_index :project_events, [ :project_id, :created_at ]
  end
end
