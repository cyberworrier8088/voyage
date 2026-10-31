# frozen_string_literal: true

require "test_helper"

module MobileViewport
  WIDTH = 390
  HEIGHT = 844
end

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # Headless Firefox reports no hover-capable pointer, which would switch off every @media (hover: hover) rule.
  driven_by :selenium, using: :headless_firefox, screen_size: [ 1400, 1100 ] do |options|
    options.add_preference("ui.primaryPointerCapabilities", 6)
    options.add_preference("ui.allPointerCapabilities", 6)
  end

  Capybara.enable_aria_label = true

  # System tests boot a real server thread, so localhost must stay reachable
  # even though the rest of the suite has net access switched off.
  setup do
    WebMock.disable_net_connect!(allow_localhost: true)
  end

  # The browser is shared across tests, so a test that shrinks the window must not leak it into the next one.
  teardown do
    page.current_window.resize_to(1400, 1100) if page.current_window.size != [ 1400, 1100 ]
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

  def screenshot(name)
    settle_the_screen

    path = Rails.root.join("tmp/screenshots/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end

  def settle_the_screen(timeout: 2)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

    until still? || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end

  def eventually(timeout: Capybara.default_max_wait_time)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

    loop do
      value = yield
      return value if value
      return nil if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.05
    end
  end

  private

  def still?
    page.evaluate_script(<<~JS)
      document.getAnimations()
        .filter((a) => a.effect && a.effect.getComputedTiming().iterations !== Infinity)
        .every((a) => a.playState === "finished" || a.playState === "idle")
    JS
  end
end
