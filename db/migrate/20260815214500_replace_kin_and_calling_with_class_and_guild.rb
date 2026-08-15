# frozen_string_literal: true

# `kin` and `calling` were six invented words each, and neither of them said
# anything to somebody who had not read the rest of the app. They become one
# class out of four that everybody already knows the shape of, plus a guild
# dealt by the server.
class ReplaceKinAndCallingWithClassAndGuild < ActiveRecord::Migration[8.1]
  # Six callings onto four classes. Arbitrary in the way any translation is,
  # but it keeps the shape of what somebody picked instead of re-rolling it,
  # and nobody logs in to find they have become something unrelated.
  CALLING_TO_CLASS = {
    "Bulwark" => "Fighter",
    "Wayfinder" => "Ranger",
    "Lamplighter" => "Ranger",
    "Artificer" => "Wizard",
    "Tinker" => "Wizard",
    "Chronicler" => "Monk"
  }.freeze

  # Named `character_class` and not `class`, which would define `User#class`
  # over the one Ruby put there and take the application down at boot.
  def up
    add_column :users, :character_class, :string
    add_column :users, :guild, :string

    say_with_time "translating callings and dealing guilds" do
      User.reset_column_information
      User.find_each do |user|
        user.update_columns(
          character_class: CALLING_TO_CLASS[user.read_attribute(:calling)],
          guild: Onboarding.random_guild
        )
      end
    end

    remove_column :users, :kin
    remove_column :users, :calling
  end

  # The guilds were never anywhere else, so rolling back throws away the deal
  # and the next migration up deals a different one. Kin cannot come back at
  # all: four classes do not carry enough to reconstruct six of anything.
  def down = raise(ActiveRecord::IrreversibleMigration)
end
