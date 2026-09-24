# frozen_string_literal: true

class RenameWizardClassToMaker < ActiveRecord::Migration[8.1]
  def up = User.where(character_class: "Wizard").update_all(character_class: "Maker")

  def down = User.where(character_class: "Maker").update_all(character_class: "Wizard")
end
