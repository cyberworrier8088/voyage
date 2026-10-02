# frozen_string_literal: true

require "test_helper"

# Ways the pot could pay out wrongly: claiming the same rainbow twice, claiming while no rainbow
# is up (a ?weather=rainbow preview included), or a new rainbow refusing someone who emptied the last one.
class RainbowPotTest < ActionDispatch::IntegrationTest
  setup do
    @finder = create_user(username: "finder")
    sign_in_as(@finder)
  end

  test "each rainbow pays its pot once per person" do
    Setting.current.update!(map_weather: "rainbow")

    post rainbow_claim_path
    assert_redirected_to overview_path
    assert_equal "You found 4 coins in the pot of gold!", flash[:notice]
    assert_equal 4, @finder.coins

    post rainbow_claim_path
    assert_equal "You already emptied this pot of gold.", flash[:alert]
    assert_equal 4, @finder.coins

    Setting.current.update!(map_weather: "clear")
    Setting.current.update!(map_weather: "rainbow")
    post rainbow_claim_path
    assert_equal 8, @finder.coins
    assert_equal 2, LedgerEntry.where(user: @finder, kind: :rainbow_pot).count
    File.write(Rails.root.join("tmp/rainbow-pot-ledger.json"),
               LedgerEntry.where(user: @finder, kind: :rainbow_pot).to_json)
  end

  test "no rainbow, no pot" do
    Setting.current.update!(map_weather: "clear")

    post rainbow_claim_path, params: { weather: "rainbow" }
    assert_redirected_to overview_path
    assert_equal "The rainbow has faded.", flash[:alert]
    assert_equal 0, @finder.coins
  end

  test "a rotation rainbow is rare and pays once for its slot" do
    tally = (0...20_000).map { |n| MapWeather.rotation(Time.zone.at(n * MapWeather::SLOT.to_i)).key }.tally
    assert_operator tally["rainbow"], :>, 0
    assert_operator tally["rainbow"] * 4, :<, tally["clear"]

    slot = (0..).find { |n| MapWeather.rotation(Time.zone.at(n * MapWeather::SLOT.to_i)).key == "rainbow" }
    travel_to Time.zone.at(slot * MapWeather::SLOT.to_i) + 5.minutes do
      post rainbow_claim_path
      post rainbow_claim_path
    end
    assert_equal 4, @finder.coins
    assert_equal slot, Rainbow.sole.slot
  end
end
