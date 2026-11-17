# frozen_string_literal: true

class CampaignStepPrizesController < ApplicationController
  before_action :set_completion

  def claim
    step = @completion.campaign_step
    unless current_user.address_on_file?
      return redirect_to map_region_path(step.campaign.region_id),
                         alert: "There's no shipping address on your Hack Club Auth account. Add one, " \
                                "then sign out and back in to claim your prize."
    end

    @completion.claim_reward! do
      ShopOrder.place_reward!(user: current_user, item: step.prize_item, user_note: params[:user_note],
                              admin_note: "Campaign step prize: #{step.campaign.title}, #{step.descriptor}")
    end

    if @completion.reward_order_id.present?
      redirect_to map_region_path(step.campaign.region_id),
                  notice: "Order ##{@completion.reward_order_id} placed. " \
                          "#{step.prize_item.name} ships once it's fulfilled."
    else
      redirect_to map_region_path(step.campaign.region_id), alert: "There's no prize to claim right now."
    end
  end

  def decline
    @completion.decline_reward!

    redirect_to map_region_path(@completion.campaign_step.campaign.region_id)
  end

  private

  def set_completion
    @completion = CampaignStepCompletion.joins(:campaign_enrollment)
                                        .where(campaign_enrollments: { user_id: current_user.id })
                                        .find(params[:id])
  end
end
