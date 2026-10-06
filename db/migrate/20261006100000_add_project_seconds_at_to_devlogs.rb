# frozen_string_literal: true

class AddProjectSecondsAtToDevlogs < ActiveRecord::Migration[8.1]
  def change
    add_column :devlogs, :project_seconds_at, :integer
  end
end
