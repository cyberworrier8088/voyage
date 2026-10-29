# frozen_string_literal: true

require "application_system_test_case"

class LandingLoadTest < ApplicationSystemTestCase
  RESOURCES = <<~JS
    performance.getEntriesByType("resource").map((r) => ({ name: r.name.replace(location.origin, ""), bytes: r.decodedBodySize }))
  JS

  def first_load(path, width:, label:)
    Capybara.using_session(label) do
      page.current_window.resize_to(width, 900)
      visit path
      assert_selector "main"
      sleep 1
      resources = page.evaluate_script(RESOURCES)

      artifact = Rails.root.join("tmp/screenshots/#{label}.json")
      FileUtils.mkdir_p(artifact.dirname)
      File.write(artifact, JSON.pretty_generate(resources))
      resources.map { |resource| resource["name"] }
    end
  end

  test "a phone downloads only the small hero and logo" do
    names = first_load(root_path, width: 500, label: "landing-load-mobile")

    assert names.any? { |name| name.include?("/landing/hero-1280-") }
    assert names.none? { |name| name.match?(%r{/landing/hero-\h+\.webp}) }
    assert_includes names, "/logo-480.webp"
  end

  test "a desktop downloads only the full hero" do
    names = first_load(root_path, width: 1400, label: "landing-load-desktop")

    assert names.any? { |name| name.match?(%r{/landing/hero-\h+\.webp}) }
    assert names.none? { |name| name.include?("/landing/hero-1280-") }
  end

  test "no sound downloads before the first interaction" do
    names = first_load(overview_path, width: 1400, label: "map-load")

    assert names.none? { |name| name.match?(/\.(mp3|ogg)\z/) }, names.grep(/\.(mp3|ogg)\z/).inspect
  end
end
