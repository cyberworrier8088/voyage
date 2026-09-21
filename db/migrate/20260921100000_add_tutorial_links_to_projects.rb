# frozen_string_literal: true

class AddTutorialLinksToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :tutorial_links, :string, array: true, default: [], null: false
  end
end
