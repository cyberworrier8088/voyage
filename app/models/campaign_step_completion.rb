# frozen_string_literal: true

class CampaignStepCompletion < ApplicationRecord
  belongs_to :campaign_enrollment, inverse_of: :step_completions
  belongs_to :campaign_step, inverse_of: :completions
  belongs_to :reward_order, class_name: "ShopOrder", optional: true

  def prize_pending? = campaign_step.prize_item_id.present? && reward_order_id.nil? && reward_declined_at.nil?
end
