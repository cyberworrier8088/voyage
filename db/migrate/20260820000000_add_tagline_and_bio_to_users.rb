class AddTaglineAndBioToUsers < ActiveRecord::Migration[8.1]
  def change
    # One line under the name, and the longer piece below it. Both are written
    # by the user whose profile it is, and both are public, so the length caps
    # are in the model as well as here.
    add_column :users, :tagline, :string
    add_column :users, :bio, :text
  end
end
