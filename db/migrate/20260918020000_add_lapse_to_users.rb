class AddLapseToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :lapse_user_id, :string
    add_column :users, :lapse_handle, :string
    add_column :users, :lapse_access_token, :text
    add_column :users, :lapse_token_expires_at, :datetime
  end
end
