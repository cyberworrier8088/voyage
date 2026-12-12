# frozen_string_literal: true

class AddMinHoursWaivedToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :min_hours_waived, :boolean, default: false, null: false
  end
end
