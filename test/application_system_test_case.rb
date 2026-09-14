# frozen_string_literal: true

require "test_helper"

module MobileViewport
  WIDTH = 390
  HEIGHT = 844
end

# `prefers-reduced-motion` is an OS-level pref Firefox reads at launch, so it can't
# be toggled from inside a running page, hence a separate driver rather than a setup block.
Capybara.register_driver :headless_firefox_still do |app|
  options = Selenium::WebDriver::Firefox::Options.new
  options.add_argument("-headless")
  options.add_preference("ui.prefersReducedMotion", 1)

  Capybara::Selenium::Driver.new(app, browser: :firefox, options: options)
end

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
