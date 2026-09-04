# frozen_string_literal: true

require "application_system_test_case"

class AdminPaletteTest < ApplicationSystemTestCase
  test "ctrl+k jumps an admin to a user's edit page" do
    target = create_user(username: "cornifer", name: "Cornifer")
    sign_in_as(create_user(admin: true))

    visit "/home"
    send_keys [ :control, "k" ]
    assert_selector ".palette__input"
    screenshot "admin-palette-open"

    # Static rows filter locally.
    send_keys "users"
    assert_selector ".palette__row", text: "Users"

    # A record query fetches rows from the server.
    find(".palette__input").set("cornifer")
    assert_selector ".palette__row", text: "@cornifer"
    screenshot "admin-palette-results"

    send_keys :enter
    assert_current_path edit_admin_user_path(target)
  end

  test "ctrl+k does nothing for a participant" do
    sign_in_as(create_user)
    visit "/home"
    send_keys [ :control, "k" ]
    assert_no_selector ".palette__input"
  end
end
