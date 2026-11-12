# frozen_string_literal: true

require "test_helper"

# A member with Slack DMs off, or no Slack account, still hears about everything that changes their coins or work.
class InAppNoticesTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user(name: "Hornet", slack_id: nil)
  end

  def bell_titles = @member.notifications.newest_first.pluck(:title)

  test "a coin adjustment shows in the bell with the amount and the reason" do
    sign_in_as create_user(role: :super_admin)
    post admin_user_coin_adjustments_path(@member), params: { adjustment: { coins: -12, reason: "Duplicate payout." } }

    note = @member.notifications.sole
    assert_equal "Your balance went down by 12 coins", note.title
    assert_equal "Duplicate payout.", note.body
  end

  test "a rejected devlog shows in the bell with the reviewer's note" do
    project = create_shipped_project(user: @member, hackatime_names: %w[thing])
    record_ship_hours(project, seconds: 3600)
    devlog = create_devlog(project)
    sign_in_as create_reviewer

    patch review_project_devlog_path(project, devlog),
          params: { verdict: "reject", devlog: { review_note: "This is the submission, not a devlog." } }

    assert_includes bell_titles, "A devlog on #{project.title} was rejected"
    assert_equal "This is the submission, not a devlog.", @member.notifications.newest_first.first.body
  end

  test "a rejected order shows in the bell, and the bell shows it to the member" do
    item = ShopItem.create!(name: "Pocket Lantern", status: :hidden)
    order = ShopOrder.create!(user: @member, shop_item: item, item_name: item.name, quantity: 1, status: :placed,
                              region: "usa", unit_coins: 5, total_coins: 5, unit_gems: 0, total_gems: 0)
    sign_in_as create_user(role: :fulfiller)
    post reject_fulfilment_order_path(order), params: { shop_order: { external_note: "Out of stock for good." } }

    assert_includes bell_titles, "Your order for Pocket Lantern was rejected"

    sign_in_as @member
    get overview_path
    assert_select ".alerts__item", text: /Pocket Lantern was rejected/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/bell_order_rejected.html"), response.body)
  end
end
