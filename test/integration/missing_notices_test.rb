# frozen_string_literal: true

require "test_helper"

class MissingNoticesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SAVED = Rails.root.join("tmp/screenshots/missing-notices")
  CONTACT = "voyage@hackclub.com"

  def messages_from(category)
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
                 .select { |message| message[:category] == category }
  end

  def save(name, text)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join(name), text)
  end

  def open_order(buyer)
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    ShopOrder.create!(user: buyer, shop_item: item, item_name: item.name, quantity: 1, status: :placed,
                      region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
  end

  test "a suspension sends one message with a contact address and never the staff reason" do
    member = create_veteran(name: "Tiso")
    order = open_order(member)
    sign_in_as create_user(admin: true)

    sent = messages_from("staff") do
      post suspend_admin_user_path(member), params: { reason: "Alt account of a banned member." }
    end.sole
    save("suspended.txt", sent[:text])

    assert member.reload.suspended?
    assert order.reload.on_hold?
    assert_includes sent[:text], "suspended"
    assert_includes sent[:text], CONTACT
    assert_includes sent[:text], "on hold"
    assert_no_match(/alt account|banned member/i, sent[:text])
  end

  test "a suspended member who opens the app is told how to reach the team" do
    member = sign_in_as create_user
    member.suspend!(reason: "Internal note.")

    get projects_path
    assert_redirected_to root_path
    assert_includes flash[:alert], CONTACT
    assert_no_match(/Internal note/, flash[:alert])
  end

  test "a Hackatime ban sends one message, and the restricted page gives a contact address" do
    member = connected_user(hackatime_trust_level: "blue")
    sign_in_as member

    sent = messages_from("staff") { member.record_hackatime_trust!(User::HACKATIME_BANNED_LEVEL) }.sole
    save("hackatime-banned.txt", sent[:text])
    assert_includes sent[:text], "Hackatime"
    assert_includes sent[:text], CONTACT
    assert_no_match(/on hold/, sent[:text])

    assert_empty(messages_from("staff") { member.record_hackatime_trust!(User::HACKATIME_BANNED_LEVEL) })

    get projects_path
    follow_redirect!
    save("restricted.html", response.body)
    assert_select "a[href=?]", "mailto:#{CONTACT}"
  end

  test "an expired Hackatime connection sends a reminder once, and a never-connected member gets none from the sweep" do
    expired = travel_to(10.days.ago) { connected_user(name: "Quirrel") }
    expired.update_columns(hackatime_token_expires_at: 1.hour.ago)
    travel_to(10.days.ago) { create_user(name: "Never Connected") }

    sent = messages_from("reminder") { WinBackSweepJob.perform_now }
    save("hackatime-expired.txt", sent.sole[:text])

    assert_equal expired.id, sent.sole[:user_id]
    assert_includes sent.sole[:text], "expired"
    assert_empty(messages_from("reminder") { WinBackSweepJob.perform_now })
  end
end
