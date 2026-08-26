# frozen_string_literal: true

# A phone number is what a courier asks for and the one thing Hack Club Auth
# does not send: the OIDC claims carry the postal address but no phone, so it
# is typed in here. Nullable, because most of the shop's prizes post fine
# without one and a required column would block every existing account.
class AddPhoneToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :phone, :string
  end
end
