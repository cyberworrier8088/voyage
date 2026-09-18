# frozen_string_literal: true

require "test_helper"

class ProfileHackatimeTest < ActionDispatch::IntegrationTest
  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    @maker.update!(hackatime_user_id: "u-42", hackatime_username: "cornifer", hackatime_access_token: "tok",
                   hackatime_token_expires_at: 1.day.from_now)
  end

  test "the owner sees their Hackatime on their own page" do
    sign_in_as(@maker)
    get profile_path("cornifer")
    assert_select ".plate__title", text: "Hackatime"
    assert_select "dd", text: /@cornifer/
    assert_select "dd", text: /#u-42/, count: 0
    assert_select "a", text: "Manage in settings"
  end

  test "an admin sees it with the account id, a stranger sees nothing" do
    sign_in_as(create_user(admin: true, username: "warden"))
    get profile_path("cornifer")
    assert_select ".plate__title", text: "Hackatime"
    assert_select "dd", text: /#u-42/
    assert_select "a", text: "Manage in settings", count: 0

    sign_in_as(create_veteran(name: "Quirrel", email: "quirrel@example.com", username: "quirrel"))
    get profile_path("cornifer")
    assert_select ".plate__title", text: "Hackatime", count: 0
  end

  test "an account without Hackatime shows no panel, even to its owner" do
    @maker.update!(hackatime_user_id: nil, hackatime_username: nil, hackatime_access_token: nil)
    sign_in_as(@maker)
    get profile_path("cornifer")
    assert_select ".plate__title", text: "Hackatime", count: 0
  end
end
