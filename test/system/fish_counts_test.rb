# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/fishing_hooks"

class FishCountsSystemTest < ApplicationSystemTestCase
  include FishingHooks

  setup do
    @angler = sign_in_as(create_user(username: "angler"))
  end

  test "the jetty panel counts catches per species and in total, and a reel-in adds to them" do
    visit "/map/fishing"
    assert_selector ".fishing__record", count: Fish.all.size
    assert_equal "", find(".fishing__total", visible: :all).text(:all)
    assert_no_selector ".fishing__record-count", text: /\S/, visible: :all

    3.times { |i| catch!("anchovy", 40 + i) }
    catch!("herring", 650)
    refresh
    assert_selector ".fishing__total", text: "4 fish"
    assert_selector "[data-species=anchovy] .fishing__record-count", text: "×3"

    hooking(Fish.find("sardine").with(difficulty: 0), seed: 1) { reel_in }

    assert_selector "[data-species=sardine] .fishing__record-count", text: "×1"
    assert_selector ".fishing__total", text: "5 fish"
    screenshot "fish-counts/light"

    execute_script("document.cookie = 'theme=dark; path=/'")
    refresh
    assert_equal "dark", evaluate_script("document.documentElement.getAttribute('data-theme')")
    assert_selector "[data-species=sardine] .fishing__record-count", text: "×1"
    assert_selector ".fishing__total", text: "5 fish"
    screenshot "fish-counts/dark"
  end

  private

  def catch!(species, grams)
    @angler.fish_catches.create!(species: species, weight_grams: grams, cast_id: SecureRandom.uuid)
  end

  def reel_in
    stage = find(".fishing-spot__water")
    mouse = page.driver.browser.action
    mouse.move_to(stage.native, 0, 0).click_and_hold.perform
    sleep 0.5
    mouse.release.perform
    assert_selector ".fishing__alert", visible: :visible, wait: FishingController::BITE_MS.max / 1000 + 2
    mouse.move_to(stage.native, 0, 0).click.perform
    assert_selector ".fishing__result", visible: :visible, wait: 10
  end
end
