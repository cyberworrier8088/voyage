class AddShipOverrideToUsers < ActiveRecord::Migration[8.1]
  def change
    # Admin permission to ship without identity verification. Its own column
    # (not ysws_eligible) because sign-in rewrites that from the provider's
    # claim, which would silently revert an admin's decision.
    add_column :users, :ship_override, :boolean, null: false, default: false
  end
end
