# frozen_string_literal: true

require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_firefox, screen_size: [ 1400, 1100 ]

  # System tests boot a real server thread, so localhost must stay reachable
  # even though the rest of the suite has net access switched off.
  setup do
    WebMock.disable_net_connect!(allow_localhost: true)
  end

  # OmniAuth's request phase is POST-only, but in test mode the callback alone
  # is enough to establish the session.
  def sign_in_as(user)
    OmniAuth.config.mock_auth[:hack_club] = OmniAuth::AuthHash.new(
      provider: "hack_club", uid: user.hca_id,
      info: { email: user.email, name: user.name },
      extra: { raw_info: { "email" => user.email, "name" => user.name } }
    )
    visit "/auth/hack_club/callback"
    user
  end
end
