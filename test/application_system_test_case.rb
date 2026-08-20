# frozen_string_literal: true

require "test_helper"

# iPhone 14/15 logical pixels: the narrow end of what turns up in practice, and
# narrow enough that anything wider is safe by implication. See
# test/system/mobile_test.rb for how a browser that will not go below 500px
# wide is made to render a page at this size anyway.
module MobileViewport
  WIDTH = 390
  HEIGHT = 844
end

# A browser belonging to someone who has asked their system for less motion.
#
# It has to be asked at launch: `prefers-reduced-motion` comes from an OS
# setting Firefox reads through this pref, and there is no way to flip it from
# inside a running page, which is the whole reason it is a driver and not a
# `setup` block. Its own name, because Capybara pools sessions by driver name
# and a second `driven_by :selenium` would hand back the first browser.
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

  # Saves a screenshot into tmp/screenshots/, once the screen has stopped
  # moving.
  #
  # The waiting is the point. Panels, cards and stat cards deal themselves in
  # when a screen arrives, so a shot taken the instant an assertion passes
  # catches half the page at 40% opacity and nine pixels low, which is not
  # what anybody looking through tmp/screenshots/ is trying to find out. It is
  # also non-deterministic, so the same commit produces a different picture
  # depending on how busy the machine was.
  def screenshot(name)
    settle_the_screen

    path = Rails.root.join("tmp/screenshots/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end

  # Waits for every finite animation on the page to have finished.
  #
  # Finite is the important word: the caret blinks, the notice dot pulses and
  # the hearth breathes forever by design, so waiting on *every* animation
  # would wait until the timeout on most of the app.
  def settle_the_screen(timeout: 2)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

    until still? || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end

  # Capybara waits on the page; this waits on the database for the same reason.
  # A block that returns nil is retried until it does not, or until the same
  # timeout Capybara would have used.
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
