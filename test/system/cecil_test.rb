# frozen_string_literal: true

require "application_system_test_case"

class CecilTest < ApplicationSystemTestCase
  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    @project = create_project(user: @maker, title: "Lumafly Lantern")
    sign_in_as(@maker)
  end

  test "an approved project puts a chest in Cecil's bubble" do
    Notification.record!(user: @maker, kind: :review, subject: @project, title: "Lumafly Lantern was approved",
                         path: "/projects/#{@project.id}",
                         payload: { "verdict" => "approved", "coins" => 65, "paid" => true, "hours" => 4.0, "gem" => false })

    visit overview_path

    assert_selector ".cecil__bubble", text: "A project got approved"
    screenshot "cecil-approved"

    click_button "Open chest"
    assert_selector ".chest-modal[role=dialog]", visible: true
    assert_selector "#chest-title", text: "Lumafly Lantern was approved"
    screenshot "cecil-chest"
    find(".chest-modal__panel").click
    click_button "Close"
    assert_no_selector ".chest-modal", visible: true
    assert_no_selector ".cecil button[aria-label=Dismiss]"
  end

  test "with nothing waiting Cecil points at the open draft" do
    @maker.activity_days.find_or_initialize_by(on: @maker.today).update!(seconds: 3600, source: :tracked)

    visit overview_path

    assert_selector ".cecil__bubble", text: "Lumafly Lantern is still a draft"
    assert_selector ".cecil__bubble .key", text: "Open project"
  end

  test "with every project shipped Cecil suggests fishing" do
    @project.update!(status: :submitted)

    visit overview_path

    assert_selector ".cecil__bubble", text: "go fishing"
    assert_selector ".cecil__bubble .key", text: "Go fishing"
  end
end
