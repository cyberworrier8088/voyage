# frozen_string_literal: true

# One-off tokens for milestones. Not coins, not spendable, no effect on
# anything — their whole value is being worth showing off, which is why the
# display surfaces matter more than the rows and why this table is as small as
# it is.
class CreateBadges < ActiveRecord::Migration[8.1]
  def change
    create_table :badges do |t|
      t.references :user, null: false, foreign_key: true

      # A string key into the catalogue in `Badges`, not an integer enum. The
      # list is going to be edited by whoever runs a round, and a migration per
      # new badge is the friction that ends with nobody adding one.
      t.string :key, null: false

      # Chosen for display, and ordered by when it was chosen so "the three you
      # picked" has a stable order without a position column to keep in step.
      t.datetime :pinned_at

      t.datetime :created_at, null: false
    end

    # Earned once, ever, enforced by the database — the awarding pass is
    # idempotent because of this index rather than because it remembers.
    add_index :badges, [ :user_id, :key ], unique: true
    add_index :badges, [ :user_id, :pinned_at ]
  end
end
