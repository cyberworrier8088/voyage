# frozen_string_literal: true

require "test_helper"

class MissingNoticesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SAVED = Rails.root.join("tmp/screenshots/missing-notices")
  CONTACT = "voyage@hackclub.com"

  def messages_from(category = nil)
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
                 .select { |message| category.nil? || message[:category] == category }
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

    sent = messages_from do
      post suspend_admin_user_path(member), params: { reason: "Alt account of a banned member." }
    end.sole
    save("suspended.txt", sent[:text])

    assert_equal "staff", sent[:category]
    assert_empty member.notifications.where(subject: order)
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

    get "/auth/hack_club/callback"
    assert_redirected_to root_path
    assert_includes flash[:alert], CONTACT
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

  def bell_titles(user) = user.notifications.order(:id).pluck(:title)

  test "an approved devlog sends a message and a bell row" do
    project = create_shipped_project(hackatime_names: %w[thing], title: "Tide Clock")
    record_ship_hours(project, seconds: 3600)
    devlog = create_devlog(project)
    sign_in_as create_reviewer

    sent = messages_from("devlog") do
      patch review_project_devlog_path(project, devlog), params: { verdict: "approve" }
    end.sole
    save("devlog-approved.txt", sent[:text])

    assert devlog.reload.approved?
    assert_includes sent[:text], "Tide Clock"
    assert_includes sent[:text], "approved"
    assert_includes sent[:text], "/settings?tab=preferences|Choose which messages you get"
    assert_includes bell_titles(project.user), "A devlog on Tide Clock was approved"
  end

  test "a changed delivery note on a fulfilled order sends the note, and an unchanged one sends nothing" do
    buyer = create_veteran
    order = open_order(buyer)
    order.update!(status: :fulfilled, fulfilled_at: Time.current)
    sign_in_as create_user(role: :fulfiller)

    sent = messages_from("shop") do
      patch buyer_note_fulfilment_order_path(order), params: { shop_order: { external_note: "Tracking: 1Z999 <UPS>" } }
    end.sole
    save("order-note.txt", sent[:text])
    assert_includes sent[:text], "Order ##{order.id}"
    assert_includes sent[:text], "1Z999"
    assert_equal 1, buyer.notifications.where(subject: order).count

    again = messages_from("shop") do
      patch buyer_note_fulfilment_order_path(order), params: { shop_order: { external_note: "Tracking: 1Z999 <UPS>" } }
      patch buyer_note_fulfilment_order_path(order), params: { shop_order: { external_note: " " } }
    end
    assert_empty again
  end

  test "the inviter hears when a circuit invitation is accepted or declined" do
    inviter = create_user(name: "Hornet", username: "hornet")
    circuit = create_circuit(inviter, name: "The Night Shift")
    joiner = create_user(username: "quirrel", hackatime_access_token: "tok", hackatime_token_expires_at: nil)
    refuser = create_user(username: "zote")
    accepted = CircuitInvitation.invite!(circuit: circuit, inviter: inviter, invitee: joiner)
    declined = CircuitInvitation.invite!(circuit: circuit, inviter: inviter, invitee: refuser)

    sign_in_as joiner
    sent = messages_from("circuit") { post accept_circuit_invitation_path(accepted) }
               .select { |message| message[:user_id] == inviter.id }.sole
    save("invitation-accepted.txt", sent[:text])
    assert_includes sent[:text], "@quirrel"
    assert_includes sent[:text], "The Night Shift"

    sign_in_as refuser
    sent = messages_from("circuit") { post decline_circuit_invitation_path(declined) }.sole
    save("invitation-declined.txt", sent[:text])
    assert_equal inviter.id, sent[:user_id]
    assert_includes sent[:text], "@zote"
    assert_empty(messages_from("circuit") { post decline_circuit_invitation_path(declined) })

    assert_equal 2, inviter.notifications.where(subject: [ accepted, declined ]).count

    sign_in_as inviter
    get notifications_path
    assert_select ".alerts__title", text: "@quirrel joined The Night Shift"
    assert_select ".alerts__title", text: "@zote declined the invitation to The Night Shift"
  end

  def priced_item
    ShopItem.create!(name: "Lumafly Lantern", tier: :micro, kind: :fun, stock: 5)
            .tap { |item| item.shop_item_regions.create!(region: :usa, hours: 1) }
  end

  test "a placed order writes a bell row when the member has Slack DMs off" do
    item = priced_item
    member = sign_in_as create_veteran(slack_dms: false, address_line_1: "1 Crossroads Way", country: "US",
                                       verification_status: "verified")

    assert_no_enqueued_jobs(only: SlackDmJob) do
      post shop_orders_path, params: { item_id: item.id, region: "usa", quantity: 1 }
    end

    order = member.shop_orders.sole
    assert_equal shop_order_path(order), member.notifications.where(subject: order).sole.path
  end

  test "the Hackatime reminder writes one bell row when the member has Slack DMs off" do
    member = travel_to(3.days.ago) { create_user(time_zone: "Asia/Tokyo", slack_dms: false) }

    travel_to(Time.current.in_time_zone("Asia/Tokyo").change(hour: 17, min: 20)) do
      assert_no_enqueued_jobs(only: SlackDmJob) { 2.times { HackatimeNudgeJob.perform_now } }
    end

    assert_equal profile_settings_path, member.notifications.sole.path
  end

  test "the draft and unspent coin reminders write one bell row each when the member muted reminders" do
    priced_item
    connected = { hackatime_access_token: "tok", hackatime_token_expires_at: nil, muted_notices: %w[reminder] }
    lapsed = travel_to(10.days.ago) { create_user(**connected) }
    draft = travel_to(10.days.ago) { create_project(user: lapsed, title: "Tide Clock") }
    VisitDay.record!(lapsed, on: 10.days.ago.to_date)
    rich = travel_to(20.days.ago) { create_veteran(**connected) }

    assert_no_enqueued_jobs(only: SlackDmJob) { 2.times { WinBackSweepJob.perform_now } }

    rows = Notification.where(user: [ lapsed, rich ]).order(:id)
    save("bell-rows.txt", rows.map { |row| "#{row.kind}: #{row.title} -> #{row.path}" }.join("\n"))
    assert_equal project_path(draft), lapsed.notifications.sole.path
    assert_equal shop_path, rich.notifications.sole.path

    sign_in_as lapsed
    get notifications_path
    assert_response :success
    save("bell-list.html", response.body)
    assert_select ".alerts__title", text: lapsed.notifications.sole.title
  end

  test "a first ship that earns a badge writes a bell row" do
    project = create_project(user: connected_user)
    member = sign_in_as project.user

    post ship_project_path(project), params: { project: { used_tutorial: "false" } }

    assert project.reload.submitted?
    row = member.notifications.find_by!(title: "You've earned a new level or badge")
    save("standing-bell-row.txt", row.body)
    assert_match(/badge|level/i, row.body)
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
