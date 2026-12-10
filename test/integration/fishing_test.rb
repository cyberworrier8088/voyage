# frozen_string_literal: true

require "test_helper"
require_relative "../support/fishing_hooks"

# Ways a catch could be faked: a forged or edited token, reporting the catch before a reel-in
# could have finished, sending the same cast twice, holding a token past its expiry, or claiming
# a catch the button presses don't produce when the server replays the reel-in.
class FishingTest < ActionDispatch::IntegrationTest
  include FishingHooks

  # A fish with no difficulty sinks into the resting bar and is caught in 350 ticks without a press.
  CALM_TICKS = 350

  setup do
    @angler = create_user(username: "angler")
    sign_in_as(@angler)
  end

  test "a cast is caught once, only after the reel-in could have finished" do
    calm = Fish.find("sardine").with(difficulty: 0)
    hooking(calm, seed: 1) do
      post fishing_cast_path, params: { power: 1 }, as: :json
      assert_response :success
      cast = response.parsed_body
      assert_nil cast["species"], "the species stays hidden until the catch"

      post fishing_reel_path, params: { token: cast["token"], toggles: [] }, as: :json
      assert_response :unprocessable_content

      travel (cast["bite_ms"] + CALM_TICKS * FishingReel::TICK_MS + 1_000) / 1000.0 do
        post fishing_reel_path, params: { token: cast["token"], toggles: [] }, as: :json
        assert_response :success
        caught = response.parsed_body
        assert caught["record"]
        assert caught["perfect"]

        fish = @angler.fish_catches.sole
        assert_equal "sardine", fish.species
        assert fish.perfect
        assert_operator fish.weight_grams, :>=, calm.min_grams
        assert_operator fish.weight_grams, :<=, calm.max_grams
        File.write(Rails.root.join("tmp/fishing-catch.json"), response.body)

        post fishing_reel_path, params: { token: cast["token"], toggles: [] }, as: :json
        assert_response :conflict
      end
    end
    assert_equal 1, @angler.fish_catches.count
  end

  test "a press that lifts the bar off a calm fish costs the perfect catch" do
    hooking(Fish.find("sardine").with(difficulty: 0), seed: 1) do
      post fishing_cast_path, params: { power: 1 }, as: :json
      cast = response.parsed_body

      travel 2.minutes do
        post fishing_reel_path, params: { token: cast["token"], toggles: [ 0, 15 ] }, as: :json
        assert_response :success
        assert_not response.parsed_body["perfect"]
        assert_not @angler.fish_catches.sole.perfect
      end
    end
  end

  test "a reported perfect catch counts for nothing when the replay lets the fish escape" do
    hooking(Fish.find("octopus"), seed: 1) do
      post fishing_cast_path, params: { power: 1 }, as: :json
      token = response.parsed_body["token"]

      travel 2.minutes do
        post fishing_reel_path, params: { token: token, toggles: [], perfect: true, shrinks: 0 }, as: :json
        assert_response :unprocessable_content
      end
    end
    assert_empty @angler.fish_catches
  end

  test "malformed button ticks catch nothing" do
    post fishing_cast_path, params: { power: 1 }, as: :json
    token = response.parsed_body["token"]

    travel 2.minutes do
      [ [ 5, 5 ], [ 9, 3 ], [ -1 ], [ "4" ], [ FishingController::MAX_TICKS + 1 ], { "a" => 1 } ].each do |toggles|
        post fishing_reel_path, params: { token: token, toggles: toggles }, as: :json
        assert_response :unprocessable_content, "accepted #{toggles.inspect}"
      end
    end
    assert_empty @angler.fish_catches
  end

  test "forged and expired tokens catch nothing" do
    forged = ActiveSupport::MessageVerifier.new("not the app secret").generate(
      { "id" => SecureRandom.uuid, "species" => "octopus", "grams" => 15_000, "bite_ms" => 0, "cast_at" => 0.0 }, purpose: :cast
    )
    post fishing_reel_path, params: { token: forged, toggles: [] }, as: :json
    assert_response :unprocessable_content

    post fishing_cast_path, params: { power: 0.5 }, as: :json
    token = response.parsed_body["token"]
    travel FishingController::CAST_TTL + 1.minute do
      post fishing_reel_path, params: { token: token, toggles: [] }, as: :json
      assert_response :unprocessable_content
    end
    assert_empty @angler.fish_catches
  end
end
