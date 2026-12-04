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
