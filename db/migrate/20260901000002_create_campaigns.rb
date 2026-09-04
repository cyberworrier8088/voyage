# frozen_string_literal: true

# Campaigns: one optional quest chain per world-map region. Steps are ordered;
# a user enrols to make progress, holds one active enrollment at a time
# (parked ones keep their rows), and progress is one consumed-event row per
# qualifying act so a given project/profile/followed thing counts once.
class CreateCampaigns < ActiveRecord::Migration[8.1]
  def change
    create_table :campaigns do |t|
      # WorldMap state id (app/assets/data/map_states.json), not a table FK.
      t.integer :region_id, null: false
      t.string :title, null: false
      t.text :description, null: false
      t.text :lore
      t.integer :gem_reward, null: false, default: 0
      t.string :badge_name
      t.string :badge_glyph
      t.integer :badge_rarity, null: false, default: 0
      t.references :reward_item, foreign_key: { to_table: :shop_items }
      t.datetime :published_at

      t.timestamps
    end
    add_index :campaigns, :region_id, unique: true

    create_table :campaign_steps do |t|
      t.references :campaign, null: false, foreign_key: true
      t.integer :position, null: false
      t.integer :kind, null: false
      t.integer :requirement, null: false, default: 1
      t.string :descriptor, null: false
      t.text :lore_after

      t.timestamps
    end
    add_index :campaign_steps, %i[campaign_id position], unique: true

    create_table :campaign_enrollments do |t|
      t.references :campaign, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.integer :status, null: false, default: 0
      t.datetime :started_at, null: false
      t.datetime :completed_at
      t.references :reward_order, foreign_key: { to_table: :shop_orders }
      t.datetime :reward_declined_at

      t.timestamps
    end
    add_index :campaign_enrollments, %i[campaign_id user_id], unique: true
    add_index :campaign_enrollments, %i[campaign_id status]
    # One active campaign per user, guaranteed here and not just in start!.
    add_index :campaign_enrollments, :user_id, unique: true, where: "status = 0",
              name: "index_campaign_enrollments_on_user_id_active"

    create_table :campaign_step_actions do |t|
      t.references :campaign_enrollment, null: false, foreign_key: true
      t.references :campaign_step, null: false, foreign_key: true
      t.integer :kind, null: false
      t.references :subject, polymorphic: true, null: false
      t.datetime :created_at, null: false
    end
    add_index :campaign_step_actions,
              %i[campaign_enrollment_id kind subject_type subject_id],
              unique: true, name: "index_campaign_step_actions_uniqueness"

    create_table :campaign_step_completions do |t|
      t.references :campaign_enrollment, null: false, foreign_key: true
      t.references :campaign_step, null: false, foreign_key: true
      t.datetime :created_at, null: false
    end
    add_index :campaign_step_completions, %i[campaign_enrollment_id campaign_step_id],
              unique: true, name: "index_campaign_step_completions_uniqueness"
  end
end
