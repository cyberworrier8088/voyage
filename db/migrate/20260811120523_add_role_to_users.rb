# frozen_string_literal: true

# One `role` column in place of the `admin` boolean. A boolean could only ever
# answer one question, and there are now three: who reviews, who administers,
# and who is trusted to hand those powers out.
#
# The old flag is backfilled and dropped rather than left in place, so there is
# never a moment where two columns both claim to say whether someone is an
# admin.
class AddRoleToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :role, :integer, default: 0, null: false
    add_index :users, :role

    # Matches User::ROLES: participant 0, reviewer 1, admin 2, super_admin 3.
    # Written as a literal rather than through the model, because a migration
    # has to keep working after the constant is renamed.
    User.reset_column_information
    User.where(admin: true).update_all(role: 2)

    remove_column :users, :admin
  end

  def down
    add_column :users, :admin, :boolean, default: false, null: false

    User.reset_column_information
    User.where(role: [ 2, 3 ]).update_all(admin: true)

    remove_index :users, :role
    remove_column :users, :role
  end
end
