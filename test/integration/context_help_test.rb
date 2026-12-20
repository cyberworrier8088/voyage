# frozen_string_literal: true

require "test_helper"

class ContextHelpTest < ActionDispatch::IntegrationTest
  test "a help link opens a readable topic when no guide has been assigned" do
    sign_in_as(create_user)

    get help_topic_path("streak")
    assert_response :success
    assert_select "h1", text: "Day streak"
    assert_select ".help-topic", text: /daily Hackatime threshold/

    get help_topic_path("unknown")
    assert_response :not_found
  end

  test "topic pages link back to the relevant feature" do
    sign_in_as(create_user)

    { "coins" => coins_path, "streak" => overview_path, "weather" => overview_path,
      "settings" => settings_path, "projects" => projects_path, "inventory" => inventory_path }.each do |topic, path|
      get help_topic_path(topic)
      assert_response :success
      assert_select ".help-topic a[href=?]", path
    end
  end

  test "participants see contextual explanations and a link to a published guide" do
    guide = Doc.create!(title: "Coins explained", heading: "Getting started", body: "Spend coins.",
                        published: true, help_topic: "coins", help_summary: "Coins buy shop items.",
                        help_detail: "Earn coins from reviewed work and spend them in the shop.")
    user = create_user
    user.update!(streak_days: 3)
    sign_in_as(user)

    get overview_path
    assert_response :success
    assert_select "[data-help='coins'] .context-help__tip", text: "Coins buy shop items."
    assert_select "[data-help='streak'] .context-help__tip", text: /consecutive days/
    assert_select "[data-weather-chip][data-help='weather'] .context-help__tip", text: /weather on Treasure Island/
    assert_select "#balance-popover a[href=?]", doc_path(guide)
  end

  test "staff-only and draft guides are never linked for participants" do
    guide = Doc.create!(title: "Review coins", heading: "Staff", body: "Review rules.",
                        audience: :reviewers, published: true, help_topic: "coins",
                        help_summary: "Private summary.")
    sign_in_as(create_user)

    get overview_path
    assert_response :success
    assert_select ".context-help__tip", text: "Private summary.", count: 0
    assert_select "a[href=?]", doc_path(guide), count: 0
  end

  test "admins can assign a guide to a help topic" do
    sign_in_as(create_user(admin: true))
    post admin_docs_path, params: { doc: {
      title: "Streaks", heading: "Getting started", body: "Track your work.", published: "1",
      help_topic: "streak", help_summary: "Track work on consecutive days.",
      help_detail: "A day counts after you reach the daily threshold."
    } }

    assert_redirected_to admin_docs_path
    assert_equal "streak", Doc.find_by!(slug: "streaks").help_topic
  end
end
