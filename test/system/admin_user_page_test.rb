# frozen_string_literal: true

require "application_system_test_case"

class AdminUserPageTest < ApplicationSystemTestCase
  setup do
    @admin = create_user(name: "Elderbug", admin: true)
    @member = create_user(name: "Quirrel", country: "Canada",
                          ship_override: true, hackatime_trust_level: User::HACKATIME_BANNED_LEVEL,
                          staff_note: "Second Hackatime account linked to the same GitHub.")
    create_shipped_project(user: @member, title: "Lantern Router")
    @member.suspend!(reason: "Hours on Lantern Router came from a second Hackatime account.")
    AdminAction.record(actor: @admin, target: @member, action: "user.suspended",
                       changes: { "reason" => @member.suspension_reason })
    @member.update_columns(birthday: Date.new(2008, 3, 14))
    sign_in_as @admin
  end

  test "standing, key facts and the staff note sit in the header, with actions beside the activity" do
    visit admin_user_path(@member)

    within "[data-testid=standing-chips]" do
      assert_text "Suspended"
      assert_text "Hackatime banned"
      assert_text "May submit unverified"
    end
    assert_field "Staff note", with: /Second Hackatime account/
    assert_text "Eligibility"
    assert_button "Lift suspension"
    assert_button "Override ban"
    assert_link "Lantern Router"
    assert_text "Hours on Lantern Router came from a second Hackatime account."
    page.driver.browser.save_full_page_screenshot(Rails.root.join("tmp/screenshots/admin-user-desktop.png").to_s)

    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit admin_user_path(@member)
    assert_button "Lift suspension"
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "no sideways scroll on a phone"
    page.driver.browser.save_full_page_screenshot(Rails.root.join("tmp/screenshots/admin-user-phone.png").to_s)
  end
end
