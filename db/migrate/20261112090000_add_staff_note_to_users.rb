class AddStaffNoteToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :staff_note, :text
  end
end
