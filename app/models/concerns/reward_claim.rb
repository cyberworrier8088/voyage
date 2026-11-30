# frozen_string_literal: true

# Each including model defines `reward_offered?`.
module RewardClaim
  extend ActiveSupport::Concern

  included do
    belongs_to :reward_order, class_name: "ShopOrder", optional: true
  end

  def reward_state
    if reward_order_id then :claimed
    elsif reward_declined_at then :declined
    elsif reward_offered? then :pending
    end
  end

  def reward_pending? = reward_state == :pending

  # Locked so a double submit places one order.
  def claim_reward!
    with_lock do
      next unless reward_pending?

      update!(reward_order: yield)
    end
  end

  def decline_reward!
    with_lock { update!(reward_declined_at: Time.current) if reward_pending? }
  end
end
