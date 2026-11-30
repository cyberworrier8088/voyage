class AddSuspensionReasonToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :suspension_reason, :text
  end
end
