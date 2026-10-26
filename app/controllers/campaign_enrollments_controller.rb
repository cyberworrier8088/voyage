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

  def choose_path
    enrollment = current_user.campaign_enrollments.find(params[:id])
    path = enrollment.campaign.paths.find(params.expect(:path_id))

    if enrollment.choose_path!(path)
      redirect_to map_region_path(enrollment.campaign.region_id), notice: "You're now on the #{path.name} path."
    else
      redirect_to map_region_path(enrollment.campaign.region_id),
                  alert: enrollment.errors.full_messages.to_sentence
    end
  end

  def claim_reward
    enrollment = current_user.campaign_enrollments.find(params[:id])
    campaign = enrollment.campaign

    unless current_user.address_on_file?
      return redirect_to map_region_path(campaign.region_id),
                         alert: "There's no shipping address on your Hack Club Auth account. Add one, " \
                                "then sign out and back in to claim your reward."
    end

    enrollment.with_lock do
      break unless enrollment.reward_pending?

      # Bypasses `place` deliberately: an earned reward is never blocked by price or stock checks.
      order = ShopOrder.create!(
        user: current_user, shop_item: campaign.reward_item,
        item_name: campaign.reward_item.name, quantity: 1, status: :placed,
        region: ShopItemRegion.region_for_country(current_user.country),
        shipping_name: current_user.shipping_name,
        shipping_address: current_user.address_lines.join("\n"),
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
                  alert: "There's no reward to claim right now."
    end
  end

  def decline_reward
    enrollment = current_user.campaign_enrollments.find(params[:id])

    enrollment.with_lock do
      break unless enrollment.reward_pending?

      enrollment.update!(reward_declined_at: Time.current)
    end

    redirect_to map_region_path(enrollment.campaign.region_id)
  end
end
