# frozen_string_literal: true

require "test_helper"

# iPhone 14/15 logical pixels. See test/system/mobile_test.rb for how a
# browser that won't go below 500px wide is made to render at this size.
module MobileViewport
  WIDTH = 390
  HEIGHT = 844
end

# `prefers-reduced-motion` is an OS-level pref Firefox reads at launch, so it
# can't be toggled from inside a running page — hence a separate driver
# rather than a setup block. Named uniquely since Capybara pools sessions by
# driver name, and a second `driven_by :selenium` would reuse the first.
Capybara.register_driver :headless_firefox_still do |app|
  options = Selenium::WebDriver::Firefox::Options.new
  options.add_argument("-headless")
  # 1 is "reduce"; 0 is "no preference".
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

  # Waits for entrance animations to settle before saving, so the screenshot
  # doesn't catch a card mid-fade-in (and isn't flaky based on machine load).
  def screenshot(name)
    settle_the_screen

    path = Rails.root.join("tmp/screenshots/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end

  # Waits only for finite animations — infinite ones (caret blink, notice
  # pulse, hearth breathing) would otherwise wait out the full timeout.
  def settle_the_screen(timeout: 2)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

    until still? || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end

  # Like Capybara's page waits, but for the database: retries the block
  # until it returns non-nil or the timeout is hit.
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
