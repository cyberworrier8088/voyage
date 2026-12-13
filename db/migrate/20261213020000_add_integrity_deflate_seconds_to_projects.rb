# frozen_string_literal: true

class AddIntegrityDeflateSecondsToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :integrity_deflate_seconds, :integer
  end
end
