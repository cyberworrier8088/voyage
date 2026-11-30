# frozen_string_literal: true

class AddLaunchStageToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :launch_stage, :string, default: "live", null: false
  end
end
