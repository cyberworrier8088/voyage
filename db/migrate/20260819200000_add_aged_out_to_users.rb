class AddAgedOutToUsers < ActiveRecord::Migration[8.1]
  def change
    # Voyage's own override, and nothing to do with the verification a claim at
    # sign-in reports: somebody who turned 19 during the round. They finish what
    # they started and spend what they earned; they do not start anything new.
    add_column :users, :aged_out, :boolean, null: false, default: false
  end
end
