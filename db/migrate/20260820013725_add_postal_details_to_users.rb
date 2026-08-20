# frozen_string_literal: true

# What the programme's base needs to post a prize: a legal name split in two,
# and the address the OIDC `address` claim already carries but this app only
# kept the country of.
class AddPostalDetailsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :first_name, :string
    add_column :users, :last_name, :string
    add_column :users, :address_line_1, :string
    add_column :users, :address_line_2, :string
    add_column :users, :city, :string
    add_column :users, :state, :string
    add_column :users, :postal_code, :string
  end
end
