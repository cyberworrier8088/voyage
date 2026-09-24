# frozen_string_literal: true

# The old classes were cosmetic and never asked about experience, so no value carries over.
class ReplaceCharacterClassWithExperienceLevel < ActiveRecord::Migration[8.1]
  def up
    rename_column :users, :character_class, :experience_level
    User.reset_column_information
    User.update_all(experience_level: nil)
  end

  def down
    rename_column :users, :experience_level, :character_class
  end
end
