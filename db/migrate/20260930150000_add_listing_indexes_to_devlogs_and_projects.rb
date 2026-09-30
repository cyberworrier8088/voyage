# frozen_string_literal: true

class AddListingIndexesToDevlogsAndProjects < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :devlogs, [ :project_id, :created_at ], algorithm: :concurrently
    remove_index :devlogs, :project_id, name: "index_devlogs_on_project_id", algorithm: :concurrently
    add_index :projects, [ :status, :created_at ], where: "deleted_at IS NULL",
      name: "index_kept_projects_on_status_and_created_at", algorithm: :concurrently
  end
end
