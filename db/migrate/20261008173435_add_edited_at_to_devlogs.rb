class AddEditedAtToDevlogs < ActiveRecord::Migration[8.1]
  def change
    add_column :devlogs, :edited_at, :datetime
  end
end
