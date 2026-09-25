# frozen_string_literal: true

class AddShippingNamesToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :address_first_name, :string
    add_column :users, :address_last_name, :string
  end
end
