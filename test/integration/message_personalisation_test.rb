# frozen_string_literal: true

require "test_helper"

class MessagePersonalisationTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SAVED = Rails.root.join("tmp/screenshots/message-personalisation")
  SATURDAY_AFTERNOON = Time.utc(2026, 10, 10, 16)

  def messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
  end

  def save(name, text)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join("#{name}.txt"), text)
    text
  end

  def linked(**attrs) = create_user(hackatime_access_token: "tok", hackatime_token_expires_at: nil, **attrs)

  test "the welcome DM and bell row name the tutorial as the first step and use the chosen username" do
    newcomer = create_newcomer(onboarding_step: Onboarding::LAST_STEP, username: "mapmaker", name: "Cornifer Mapson")
    sign_in_as newcomer
    post accept_onboarding_path(step: Onboarding::LAST_STEP)

    welcome = messages_from { post finish_onboarding_path(step: Onboarding::LAST_STEP) }
              .find { |message| message[:category] == "welcome" }
    text = save("welcome", welcome[:text])
    bell = newcomer.notifications.welcome.sole

    assert newcomer.reload.onboarded?
    assert_includes text, "@mapmaker"
    assert_no_match(/Cornifer/, text)
    assert_match(/tutorial/i, text)
    assert_no_match(/screenshot/i, text)
    assert_match(/tutorial/i, bell.body)
    assert_equal "Welcome to #{Keep::NAME}", bell.title
    save("welcome-bell", "#{bell.title}\n#{bell.body}")
  end

  test "reminders state the balance and an item, the circuit and its hours, and the project" do
    travel_to(SATURDAY_AFTERNOON)
    Setting.current.update!(circuit_threshold_hours: 4)

    rich = travel_to(20.days.ago) { create_veteran(name: "Sly", country: "US", hackatime_access_token: "tok", hackatime_token_expires_at: nil) }
    VisitDay.record!(rich)
    cheap = ShopItem.create!(name: "Lumafly <lantern>", stock: 3)
    cheap.shop_item_regions.create!(region: :usa, hours: 1)
    ShopItem.create!(name: "Pale Ore", stock: 3).shop_item_regions.create!(region: :usa, hours: 500)
    ShopItem.create!(name: "Sold Out Charm", stock: 0).shop_item_regions.create!(region: :usa, hours: 2)
    ShopItem.create!(name: "Canada Only Map", stock: 3).shop_item_regions.create!(region: :canada, hours: 2)

    short, done = 2.times.map { |i| linked(name: "Hornet #{i}") }
    circuit = create_circuit(short, done, name: "The <Night> Shift")
    week = circuit.current_week!
    week.members.find_by!(user: done).update!(logged_at: Time.current)
    week.members.find_by!(user: short).update!(logged_seconds: 5400)

    by_user = messages_from { WinBackSweepJob.perform_now }
              .select { |message| message[:category] == "reminder" }.index_by { |message| message[:user_id] }

    coins = save("coins-unspent", by_user.fetch(rich.id)[:text])
    assert_includes coins, rich.spendable_coins.to_s
    assert_includes coins, "Lumafly &lt;lantern&gt;"
    assert_no_match(/Pale Ore|Sold Out|Canada Only/, coins)

    hours = save("circuit-short-hours", by_user.fetch(short.id)[:text])
    assert_includes hours, "The &lt;Night&gt; Shift"
    assert_includes hours, "1.5h"
    assert_includes hours, "4h"
    assert_no_match(/about 2 days/, hours)
  end

  test "the coins reminder states the balance alone when no item fits" do
    travel_to(SATURDAY_AFTERNOON)
    rich = travel_to(20.days.ago) { create_veteran(country: "US", hackatime_access_token: "tok", hackatime_token_expires_at: nil) }
    ShopItem.create!(name: "Canada Only Map", stock: 3).shop_item_regions.create!(region: :canada, hours: 1)

    text = save("coins-unspent-no-item",
                messages_from { WinBackSweepJob.perform_now }.find { |message| message[:user_id] == rich.id }[:text])

    assert_includes text, rich.spendable_coins.to_s
    assert_no_match(/Canada Only/, text)
  end

  test "the Hackatime reminder names the newest project and keeps its wording with none" do
    with_project, without = travel_to(3.days.ago) { [ create_user(name: "Quirrel"), create_user(name: "Zote") ] }
    create_project(user: with_project, title: "Nail <Polisher>")
    travel_to(Time.current.in_time_zone(with_project.time_zone_or_default).change(hour: HackatimeNudgeJob::SEND_AT_HOUR))

    by_user = messages_from { HackatimeNudgeJob.perform_now }.index_by { |message| message[:user_id] }

    assert_includes save("hackatime-with-project", by_user.fetch(with_project.id)[:text]), "Nail &lt;Polisher&gt;"
    assert_match(/Hackatime/, save("hackatime-no-project", by_user.fetch(without.id)[:text]))
  end

  test "a mention DM quotes the comment and says where it was written" do
    mentioned = create_user(username: "maplebrook")
    author = sign_in_as create_user(username: "tiso")
    devlog = create_devlog(create_shipped_project(user: create_user(username: "bramric")))

    mention = messages_from { post devlog_comments_path(devlog), params: { body: "@maplebrook does <this> look right?" } }
              .find { |message| message[:category] == "mention" }
    text = save("mention", mention[:text])

    assert_equal mentioned.id, mention[:user_id]
    assert_includes text, "@#{author.username}"
    assert_includes text, "does &lt;this&gt; look right?"
    assert_match(/devlog comment/, text)
  end

  test "a reviewer's message, a staff message and a grant say who wrote and what changed" do
    member = create_user(name: "Myla")
    project = create_shipped_project(user: member, title: "Crystal Lamp")
    admin = sign_in_as create_user(admin: true, name: "Elderbug", username: "elderbug")

    shared = messages_from do
      post review_project_comments_path(project), params: { project_event: { body: "Add a demo video.", internal: "0" } }
    end.find { |message| message[:text].include?("Add a demo video.") }
    review_text = save("reviewer-message", shared[:text])
    assert_match(/reviewer/i, review_text)
    assert_no_match(/admin/i, review_text)
    assert_no_match(/elderbug/i, review_text)

    staff = messages_from { post message_admin_user_path(member), params: { message: "Fix your postcode." } }.sole
    staff_text = save("staff-message", staff[:text])
    assert_includes staff_text, "@elderbug"
    assert_match(/staff/i, staff_text)
    assert_no_match(/the team/i, staff_text)

    grant = messages_from do
      LedgerEntry.grant!(user: member, kind: :granted, coins: 20, reason: "Helped at the workshop.", actor: admin)
    end.find { |message| message[:category] == "grant" }
    grant_text = save("grant", grant[:text])
    assert_includes grant_text, "Helped at the workshop."
    assert_match(/balance/i, grant_text)
    assert_includes grant_text, member.reload.spendable_coins.to_s
    assert_includes grant_text, coins_path
  end

  test "every template labels a quoted reason the same way" do
    templates = Rails.root.glob("app/views/notices/*.slocks").to_h { |path| [ path.basename.to_s, path.read ] }

    assert_empty templates.select { |_, body| body.match?(/The reason given|Reason given/) }.keys
    assert_empty templates.select { |_, body| body.match?(/from the team|Message from an admin/) }.keys
  end
end
