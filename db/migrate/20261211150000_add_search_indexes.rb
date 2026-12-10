class AddSearchIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :users, "lower(username) text_pattern_ops", name: "index_users_on_lower_username_pattern",
              algorithm: :concurrently, if_not_exists: true
    add_index :devlogs, :body, name: "index_devlogs_on_body_trgm", using: :gin, opclass: :gin_trgm_ops,
              algorithm: :concurrently, if_not_exists: true
  end
end
