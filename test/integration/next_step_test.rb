# frozen_string_literal: true

require "test_helper"

class NextStepTest < ActionDispatch::IntegrationTest
  SAVED = Rails.root.join("tmp/screenshots/landing-and-home")

  test "Cecil and the journal offer the same action as a member moves through the steps" do
    create_tutorial_reward
    user = connected_user(tour_seen_at: nil)
    create_tutorial_project(user)
    sign_in_as(user)
    assert_same_action "Go to shop", shop_path

    user.decline_tutorial_reward!
    assert_same_action "New project", new_project_path

    draft = create_project(user: user, title: "Lumafly Lantern")
    assert_same_action "Open project", project_path(draft)

    rejected = create_shipped_project(user: user, title: "Wayward Compass")
    rejected.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    assert_same_action "Open project", project_path(rejected)
    save "next-step-rejected"
  end

  test "an unlinked member is asked to connect Hackatime by both" do
    user = create_user(name: "Tiso")
    create_project(user: user)
    sign_in_as(user)

    get overview_path

    assert_select ".next-step form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"
    assert_select ".cecil__bubble form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"
    save "next-step-hackatime"
  end

  private

  def assert_same_action(label, href)
    get overview_path

    assert_select ".next-step a.next-step__action[href=?]", href, text: /#{label}\z/
    assert_select ".cecil__bubble a[href=?]", href, text: label
  end

  def save(name)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join("#{name}.html"), response.body)
  end
end
