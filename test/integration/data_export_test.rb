# frozen_string_literal: true

require "test_helper"

class DataExportTest < ActionDispatch::IntegrationTest
  test "a member downloads their own data without credentials or staff notes" do
    member = create_user
    member.update_columns(hackatime_access_token: "secret-token-value")
    project = create_project(user: member)
    devlog = create_devlog(project)
    devlog.update_columns(review_note: "internal reviewer note")
    other = create_user
    create_project(user: other, title: "Someone else's thing")
    sign_in_as(member)

    get settings_path
    assert_select "a[href=?]", export_settings_path

    get export_settings_path
    assert_response :success
    assert_match(/attachment; filename=".*-data-.*\.json"/, response.headers["Content-Disposition"])
    data = JSON.parse(response.body)
    assert_equal member.email, data.dig("account", "email")
    assert_equal [ project.id ], data["projects"].map { it["id"] }
    assert_equal [ devlog.id ], data["devlogs"].map { it["id"] }
    assert_no_match(/secret-token-value/, response.body)
    assert_no_match(/internal reviewer note/, response.body)
    assert_no_match(/Someone else's thing/, response.body)
  end

  test "the export holds the member's badges, stickers, catches, campaigns, circuits, notifications and tbh save" do
    member = create_user(username: "exportee", avatar_parts: { "body" => "body-2" })
    other = create_user(username: "bystander")
    campaign = create_published_campaign
    [ member, other ].each do |user|
      user.badges.create!(key: "first_ship")
      user.sticker_grants.create!(key: "cassette")
      user.fish_catches.create!(cast_id: SecureRandom.uuid, species: "sardine",
                                weight_grams: user == member ? 111 : 999_001)
      user.campaign_enrollments.create!(campaign: campaign, started_at: Time.current)
      create_circuit(user, name: user == member ? "Member circuit" : "Other circuit")
      Notification.record!(user: user, kind: :follow, title: user == member ? "Member note" : "Other note",
                           path: "/", payload: { "actor_ids" => [ 424_242 ] })
      user.create_tbh_game!(bank: user == member ? 12.5 : 777_777.0)
    end
    member.campaign_enrollments.sole.update!(reward_declined_at: Time.current)
    member.placed_guestbook_stickers.create!(user: other, kind: "yay", x: 0.5, y: 0.5)
    other.placed_guestbook_stickers.create!(user: member, kind: "heart", x: 0.25, y: 0.25)
    sign_in_as(member)

    get export_settings_path
    assert_response :success
    path = Rails.root.join("tmp/screenshots/feature-gaps/export.json")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, response.body)

    data = JSON.parse(response.body)
    assert_equal({ "body" => "body-2" }, data.dig("account", "avatar_parts"))
    assert_equal %w[first_ship], data["badges"].map { it["key"] }
    assert_equal %w[cassette], data["stickers"].map { it["key"] }
    assert_equal [ [ other.id, "yay" ] ], data["guestbook_stickers_placed"].map { [ it["user_id"], it["kind"] ] }
    assert_equal [ 111 ], data["fish_catches"].map { it["weight_grams"] }
    assert_equal [ campaign.id ], data["campaign_enrollments"].map { it["campaign_id"] }
    assert data["campaign_enrollments"].sole["reward_declined_at"]
    assert_equal member.circuit_memberships.pluck(:circuit_id), data["circuit_memberships"].map { it["circuit_id"] }
    assert_equal [ "Member note" ], data["notifications"].map { it["title"] }
    assert_equal 12.5, data.dig("tbh_game", "bank")

    [ "999001", "Other circuit", "Other note", "777777", "424242", "heart" ].each do |foreign|
      assert_no_match(/#{foreign}/, response.body)
    end
  end

  test "the export leaves out notifications the member's notification list hides" do
    member = create_user
    gone = create_project(user: member, title: "Removed thing")
    Notification.record!(user: member, kind: :review, subject: gone, title: "Hidden review note", path: "/")
    Notification.record!(user: member, kind: :follow, title: "Visible note", path: "/")
    gone.update_columns(deleted_at: Time.current)
    sign_in_as(member)

    get export_settings_path

    assert_equal [ "Visible note" ], JSON.parse(response.body)["notifications"].map { it["title"] }
  end

  test "the export holds profile choices, history, unlocks, quests, invitations and file names" do
    member = create_user(username: "exportee", avatar_parts: { "body" => "body-2" })
    other = create_user(username: "bystander")
    member.update!(card_color: "grape", guild: Onboarding::GUILD_NAMES.last, muted_notices: Notice::OPTIONAL_KEYS.first(1))
    member.avatar.attach(screenshot_upload(as: "me.png"))
    project = create_project(user: member, hackatime_names: %w[lantern-firmware])
    devlog = create_devlog(project)
    devlog.media.attach(screenshot_upload(as: "progress.png"))
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    circuit = create_circuit(member, name: "Member circuit")
    [ member, other ].each do |user|
      user.former_usernames.create!(username: "#{user.username}-old")
      user.saved_shop_items.create!(shop_item: item)
      user.activity_days.create!(on: Date.new(2026, 11, 2), seconds: user == member ? 1_801 : 999_002)
      user.visit_days.create!(on: Date.new(2026, 11, 3))
      user.unlocks.create!(kind: :avatar_part, key: "#{user.username}-hat")
      WeeklyQuestCompletion.create!(user: user, quest_key: user == member ? "weekly_hours" : "weekly_cheer",
                                    week_of: Date.new(2026, 11, 2))
    end
    sent = CircuitInvitation.create!(circuit: circuit, inviter: member, invitee: other, expires_at: 1.day.from_now)
    received = CircuitInvitation.create!(circuit: create_circuit(other, name: "Other circuit"), inviter: other,
                                         invitee: member, expires_at: 1.day.from_now)
    sign_in_as(member)

    get export_settings_path
    assert_response :success
    path = Rails.root.join("tmp/screenshots/ui-edge-cases/export.json")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, response.body)

    data = JSON.parse(response.body)
    account = data["account"]
    assert_equal [ member.portrait, member.sigil, "grape", nil, Onboarding::GUILD_NAMES.last, member.experience_level,
                   Notice::OPTIONAL_KEYS.first(1) ],
                 account.values_at(*%w[portrait sigil card_color profile_frame guild experience_level muted_notices])
    assert account.key?("profile_frame")
    assert_equal %w[exportee-old], data["former_usernames"].map { it["username"] }
    assert_equal [ item.id ], data["saved_shop_items"].map { it["shop_item_id"] }
    assert_equal %w[lantern-firmware], data["hackatime_links"].map { it["hackatime_project_name"] }
    assert_includes data["activity_days"].map { it["seconds"] }, 1_801
    assert_includes data["visit_days"].map { it["on"] }, "2026-11-03"
    assert_equal %w[exportee-hat], data["unlocks"].map { it["key"] }
    assert_includes data["weekly_quest_completions"].map { it["quest_key"] }, "weekly_hours"
    assert_equal [ sent.id, received.id ], data["circuit_invitations"].map { it["id"] }
    files = data["files"].to_h { [ it["filename"], it ] }
    assert_equal %w[me.png progress.png screenshot.png], files.keys.sort
    assert_equal member.avatar.byte_size, files.dig("me.png", "byte_size")
    assert_no_match(%r{/rails/active_storage|/blobs/}, response.body)
    [ "999002", "bystander-old", "bystander-hat", "weekly_cheer" ].each do |foreign|
      assert_no_match(/#{foreign}/, response.body)
    end
  end

  test "a member who never played tbh still gets an export" do
    sign_in_as(create_user)

    get export_settings_path

    assert_response :success
    assert_nil JSON.parse(response.body)["tbh_game"]
  end

  test "an admin viewing as a member can't download their data" do
    admin = create_user(admin: true)
    member = create_user
    sign_in_as(admin)
    post admin_user_impersonation_path(member)

    get export_settings_path
    assert_redirected_to settings_path
  end

  test "a signed-out visitor is sent to sign in" do
    get export_settings_path
    assert_redirected_to root_path
  end
end
