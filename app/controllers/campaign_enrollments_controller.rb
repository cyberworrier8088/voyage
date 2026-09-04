# frozen_string_literal: true

class CampaignEnrollmentsController < ApplicationController
  def create
    campaign = Campaign.published.find(params.expect(:campaign_id))
    enrollment = CampaignEnrollment.start!(user: current_user, campaign: campaign)

    if enrollment.errors.any?
      redirect_to map_region_path(campaign.region_id),
                  alert: enrollment.errors.full_messages.to_sentence
    else
      redirect_to map_region_path(campaign.region_id),
                  notice: "You're on #{campaign.title} now."
    end
  end

  def claim_reward
    enrollment = current_user.campaign_enrollments.find(params[:id])
    campaign = enrollment.campaign

    enrollment.with_lock do
      break unless enrollment.reward_pending?

      # A zero-cost order straight into the normal fulfilment queue. Bypasses
      # `place` deliberately: an earned reward is never blocked by price or
      # stock checks.
      order = ShopOrder.create!(
        user: current_user, shop_item: campaign.reward_item,
        item_name: campaign.reward_item.name, quantity: 1, status: :placed,
        region: ShopItemRegion.region_for_country(current_user.country),
        unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0,
        user_note: params[:user_note].to_s[0, 500].presence,
        admin_note: "Campaign reward: #{campaign.title}"
      )
      enrollment.update!(reward_order: order)
    end

    if enrollment.reward_order_id.present?
      redirect_to map_region_path(campaign.region_id),
                  notice: "Order ##{enrollment.reward_order_id} placed. " \
                          "#{campaign.reward_item.name} ships once it's fulfilled."
    else
      redirect_to map_region_path(campaign.region_id),
                  alert: "There is no reward waiting to claim."
    end
  end

  def decline_reward
    enrollment = current_user.campaign_enrollments.find(params[:id])

    enrollment.with_lock do
      break unless enrollment.reward_pending?

      enrollment.update!(reward_declined_at: Time.current)
    end

    redirect_to map_region_path(enrollment.campaign.region_id),
                notice: "No merch, then. The gems and badge are already yours."
  end
end
