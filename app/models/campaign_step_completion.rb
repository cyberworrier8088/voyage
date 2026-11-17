# frozen_string_literal: true

class CampaignStepCompletion < ApplicationRecord
  include RewardClaim

  belongs_to :campaign_enrollment, inverse_of: :step_completions
  belongs_to :campaign_step, inverse_of: :completions

  def reward_offered? = campaign_step.prize_item_id.present?
end
