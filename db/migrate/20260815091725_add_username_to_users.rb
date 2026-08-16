# frozen_string_literal: true

class AddUsernameToUsers < ActiveRecord::Migration[8.1]
  def change
    # Nullable: an account exists from the first sign-in, and the name is
    # chosen (or suggested) later. Stored already lowercased, so the unique
    # index is enough on its own and there is no case-insensitive collation to
    # get wrong.
    add_column :users, :username, :string
    add_index :users, :username, unique: true

    # Public by default, which is only honest because onboarding says so and
    # shows the link. See the last onboarding step.
    add_column :users, :profile_public, :boolean, default: true, null: false

    # Every name an account has answered to. Two jobs, both about links that
    # have already left the site: /u/old-name keeps resolving, and nobody else
    # can pick up a name somebody has been sharing.
    create_table :former_usernames do |t|
      t.references :user, null: false, foreign_key: true
      t.string :username, null: false
      t.timestamps
    end
    add_index :former_usernames, :username, unique: true
  end
end
