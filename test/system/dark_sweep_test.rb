# frozen_string_literal: true

require "application_system_test_case"

# Renders member pages in the light and dark themes and compares the measured colours.
# Saves tmp/screenshots/dark-sweep/<page>.png, light/<page>.png and findings.json.
class DarkSweepTest < ApplicationSystemTestCase
  PROBE = File.read(File.expand_path("dark_sweep_probe.js", __dir__))
  INPUTS = /\A(input|textarea|select)\b|\.field\b|\.tick\b|\.composer\b/

  setup do
    @maker = connected_user(name: "Quirrel", username: "quirrel", bio: "Maps and lanterns.")
    @viewer = create_veteran(name: "Hornet", username: "hornet")
    @project = create_project(user: @maker, title: "Wayward Compass", hackatime_names: %w[compass])
    @project.hackatime_links.first.update!(counted_seconds: 11.hours.to_i)
    @devlog = create_devlog(@project)
    @released = create_released_project(user: @maker, title: "Map Inks")
    create_devlog(@released)
    @viewer.follow!(@maker)
    @viewer.like!(@devlog)
    @findings = {}
  end

  test "member pages keep their contrast and surface steps in the dark theme" do
    sweep @maker, {
      "projects" => "/projects",
      "project-owner" => "/projects/#{@project.id}",
      "project-released-owner" => "/projects/#{@released.id}",
      "project-new" => "/projects/new",
      "project-edit" => "/projects/#{@project.id}/edit",
      "user-page" => "/u/quirrel",
      "user-projects" => "/u/quirrel/projects",
      "settings" => "/settings",
      "coins" => "/coins",
      "inventory" => "/inventory",
      "feed" => "/feed",
      "feed-popular" => "/feed/popular",
      "feed-for-you" => "/feed/for-you",
      "feed-projects" => "/feed/projects",
      "shop" => "/shop",
      "guides" => "/guides",
      "notifications" => "/notifications"
    }

    visit "/feed"
    find("body").send_keys([ :control, "k" ])
    find(".palette__input").send_keys("quir")
    assert_text "@quirrel"
    full_shot "palette"

    sweep @viewer, {
      "project-public" => "/projects/#{@project.id}",
      "user-page-other" => "/u/quirrel"
    }

    sweep nil, {
      "project-signed-out" => "/projects/#{@released.id}",
      "user-page-signed-out" => "/u/quirrel"
    }

    @findings.each do |name, found|
      assert_empty found[:text], "#{name}: text that only fails contrast in dark"
      assert_empty found[:holes], "#{name}: fills that only go darker than their card in dark"
    end
  ensure
    path = Rails.root.join("tmp/screenshots/dark-sweep/findings.json")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, JSON.pretty_generate(@findings))
  end

  private

  def sweep(user, pages)
    Capybara.reset_sessions!
    page.current_window.resize_to(1400, 2600)
    user ? sign_in_as(user) : visit("/")
    execute_script("localStorage.setItem('keep:transitions', 'off')")

    pages.each do |name, path|
      light = measure(path, "light")
      full_shot "light/#{name}"
      dark = measure(path, "dark")
      full_shot name
      @findings[name] = compare(light, dark)
    end
  end

  def measure(path, theme)
    execute_script("document.cookie = 'theme=#{theme}; path=/'")
    visit path
    assert_no_text "We're sorry, but something went wrong", wait: 0
    assert_equal theme, evaluate_script("document.documentElement.getAttribute('data-theme')")
    settle_the_screen
    evaluate_script(PROBE)
  end

  def full_shot(name)
    path = Rails.root.join("tmp/screenshots/dark-sweep/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.driver.browser.save_full_page_screenshot(path.to_s)
  end

  # A hole is a fill that drops much further below a dark card in dark than below its card
  # in light, as the ground-* tokens did.
  def compare(light, dark)
    light_steps = light["surfaces"].to_h { |s| [ s["key"], s["step"] ] }
    holes = dark["surfaces"].select do |s|
      light_step = light_steps.fetch(s["key"], 0)
      s["step"] < -0.04 && s["step"] < 2 * [ light_step, 0 ].min && !s["el"].match?(INPUTS) && dark_hex?(s["behind"])
    end

    light_text = light["text"].index_by { |t| t["key"] }
    text = dark["text"].select do |t|
      lt = light_text[t["key"]]
      t["ratio"] < t["min"] && (lt.nil? || lt["ratio"] >= lt["min"])
    end

    { holes: holes, text: text }
  end

  def dark_hex?(hex)
    hex.delete("#").scan(/../).sum { |c| c.to_i(16) } < 3 * 96
  end
end
