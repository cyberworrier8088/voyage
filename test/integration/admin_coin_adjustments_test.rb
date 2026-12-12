# frozen_string_literal: true

require "test_helper"

class AdminCoinAdjustmentsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  setup do
    @boss = create_user(role: :super_admin)
    @maker = create_user
    sign_in_as @boss
  end

  test "a super admin adds and removes coins with a reason" do
    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "50", reason: "Helped at the event." } }
    assert_redirected_to admin_user_path(@maker)
    assert_equal 50, @maker.reload.coins

    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "-20", reason: "Duplicate payout." } }
    assert_equal 30, @maker.reload.coins

    entry = @maker.ledger_entries.newest_first.first
    assert_equal @boss, entry.actor
    assert_equal "Duplicate payout.", entry.reason
    assert_equal({ "coins" => { "from" => 50, "to" => 30 } },
                 AdminAction.newest_first.first.details)
    dm = enqueued_jobs.select { |job| job["job_class"] == "SlackDmJob" }.last["arguments"].first
    assert_match(/went down by \*20 coins\*/, dm["text"])

    follow_redirect!
    assert_select "body", text: /Duplicate payout\./
    assert_select "body", text: /30 earned/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/admin_coin_adjustments.html"), response.body)
  end

  test "a reason and a nonzero amount are required" do
    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "10", reason: "  " } }
    assert_redirected_to admin_user_path(@maker)
    assert_match(/Reason can't be blank/, flash[:alert])

    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "0", reason: "Nothing." } }
    assert_match(/Coins must be other than 0/, flash[:alert])

    assert_equal 0, @maker.reload.coins
  end

  test "one adjustment is capped either way, and a super admin can adjust their own balance" do
    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "501", reason: "Prize." } }
    assert_redirected_to admin_user_path(@maker)
    assert_equal "Coins must be between -500 and 500", flash[:alert]

    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "-501", reason: "Clawback." } }
    assert_equal "Coins must be between -500 and 500", flash[:alert]
    assert_equal 0, @maker.reload.coins

    post admin_user_coin_adjustments_path(@boss), params: { adjustment: { coins: "500", reason: "Ran the event." } }
    assert_equal 500, @boss.reload.coins
  end

  test "a plain admin sees the balance but cannot adjust coins or see the form" do
    sign_in_as create_user(admin: true)

    get admin_user_path(@maker)
    assert_select ".tally", text: "0 earned · 0 to spend"
    assert_select "form[action=?]", admin_user_coin_adjustments_path(@maker), count: 0

    post admin_user_coin_adjustments_path(@maker), params: { adjustment: { coins: "50", reason: "Mine now." } }
    assert_redirected_to admin_root_path
    assert_equal 0, @maker.reload.coins
  end
end
