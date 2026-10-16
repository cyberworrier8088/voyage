# frozen_string_literal: true

class AddCardColorToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :card_color, :string, null: false, default: "sky"
  end
end
