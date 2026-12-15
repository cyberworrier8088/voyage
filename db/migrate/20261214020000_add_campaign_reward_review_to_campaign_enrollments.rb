# frozen_string_literal: true

class AddCampaignRewardReviewToCampaignEnrollments < ActiveRecord::Migration[8.1]
  def change
    add_column :campaign_enrollments, :reward_review_at, :datetime
  end
end
