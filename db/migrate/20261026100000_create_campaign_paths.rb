# frozen_string_literal: true

class CreateCampaignPaths < ActiveRecord::Migration[8.1]
  def change
    create_table :campaign_paths do |t|
      t.references :campaign, null: false, foreign_key: true
      t.string :name, null: false
      t.text :description
      t.integer :position, null: false
      t.timestamps
    end
    add_index :campaign_paths, %i[campaign_id position], unique: true

    change_table :campaign_steps do |t|
      t.references :campaign_path, foreign_key: true
      t.integer :coins, null: false, default: 0
      t.integer :gems, null: false, default: 0
      t.string :prize
    end

    add_reference :campaign_enrollments, :campaign_path, foreign_key: true
  end
end
