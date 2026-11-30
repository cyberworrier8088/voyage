# frozen_string_literal: true

require "application_system_test_case"

class HackatimeRestrictionTest < ApplicationSystemTestCase
  test "a banned member sees the restricted page with a contact address" do
    member = create_user(hackatime_access_token: "tok", hackatime_token_expires_at: nil,
                         hackatime_trust_level: User::HACKATIME_BANNED_LEVEL)
    sign_in_as member
    visit projects_path

    assert_link "voyage@hackclub.com", href: "mailto:voyage@hackclub.com"
    screenshot "missing-notices/restricted"
  end
end
