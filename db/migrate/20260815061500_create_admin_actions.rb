# frozen_string_literal: true

# What an admin did, to whom, and what it changed.
#
# `project_events` already covers everything that happens to a submission, and
# the reason this is a second table rather than a widening of that one is that
# most of what an admin does does not happen to a submission at all: appointing
# a reviewer, moving somebody's counting start date, closing the round. Those
# had no record anywhere before this, which meant the one class of change with
# the most power behind it was the only one nobody could audit.
class CreateAdminActions < ActiveRecord::Migration[8.1]
  def change
    create_table :admin_actions do |t|
      # Never null. An entry with no actor is not an audit record, it is a
      # rumour, so anything the program does on its own belongs in the ledger
      # or the project trail instead of here.
      t.references :actor, null: false, foreign_key: { to_table: :users }

      # Who or what it was done to. Polymorphic because it is a user today, a
      # Setting or an Award tomorrow.
      t.references :target, polymorphic: true, null: false

      # A dotted string rather than an enum: this list is going to grow every
      # time the admin area does, and a migration per new kind of action is the
      # kind of friction that ends with somebody not logging one.
      t.string :action, null: false

      # `{ field => { "from" =>, "to" => } }`, the same shape
      # ProjectEvent#details already uses for an edit, so one reader can render
      # both.
      t.json :details

      t.datetime :created_at, null: false
    end

    add_index :admin_actions, [ :target_type, :target_id, :created_at ],
              name: "index_admin_actions_on_target_and_time"
    add_index :admin_actions, [ :actor_id, :created_at ]
  end
end
