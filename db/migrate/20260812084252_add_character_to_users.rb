# frozen_string_literal: true

# The character a participant builds on their way in, and the marker for how
# far through that they got.
#
# Additive only: every column is nullable or defaulted, so an account that
# existed before this migration is valid the moment it lands. Those accounts
# are backfilled to the last step rather than the first — someone who has been
# using the app for a week should not be handed a character sheet on their next
# page load.
class AddCharacterToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :character_name, :string
    add_column :users, :kin, :string
    add_column :users, :calling, :string
    add_column :users, :portrait, :string

    # The standard array, spread across four abilities. Null until the
    # participant has assigned them, so "not chosen yet" is distinguishable
    # from "chose the lowest".
    add_column :users, :might, :integer
    add_column :users, :craft, :integer
    add_column :users, :wits, :integer
    add_column :users, :spirit, :integer

    add_column :users, :onboarding_step, :integer, default: 0, null: false
    add_index :users, :onboarding_step

    # 3 is `done`. Anyone already here has already done the only thing
    # onboarding exists to get them to.
    up_only do
      execute "UPDATE users SET onboarding_step = 3"
    end
  end
end
