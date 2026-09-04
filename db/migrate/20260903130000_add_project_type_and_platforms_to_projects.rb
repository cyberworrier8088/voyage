# frozen_string_literal: true

# Nullable `project_type`: submissions from before this rule existed carry no
# type, and only `ship!` requires one.
class AddProjectTypeAndPlatformsToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :project_type, :integer
    add_column :projects, :platforms, :string, array: true, default: [], null: false

    add_index :projects, :project_type
    add_index :projects, :platforms, using: :gin
  end
end
