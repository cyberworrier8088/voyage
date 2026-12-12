# frozen_string_literal: true

# The pin is otherwise created at the stickers step or at sign-in, so members already past that step need theirs here.
class BackfillHackatimeNotices < ActiveRecord::Migration[8.1]
  def up
    ordered = ShopOrder.joins(:shop_item).where(shop_items: { tutorial_reward: true }).select(:user_id)
    User.where.not(tutorial_reward_declined_at: nil).or(User.where(id: ordered)).find_each(&:sync_hackatime_notice!)
  end

  def down; end
end
