# frozen_string_literal: true

require "test_helper"

# Ways a catch could be faked: a forged or edited token, reporting the catch before a reel-in
# could have finished, sending the same cast twice, or holding a token past its expiry.
class FishingTest < ActionDispatch::IntegrationTest
  setup do
    @angler = create_user(username: "angler")
    sign_in_as(@angler)
  end

  test "a cast is caught once, only after the reel-in could have finished" do
    post fishing_cast_path, params: { power: 1 }, as: :json
    assert_response :success
    cast = response.parsed_body
    assert_includes Fish.all.map(&:motion), cast["motion"]
    assert_nil cast["species"], "the species stays hidden until the catch"

    post fishing_reel_path, params: { token: cast["token"], perfect: true }, as: :json
    assert_response :unprocessable_content

    travel (cast["bite_ms"] + FishingController::MIN_REEL_MS + 1_500) / 1000.0 do
      post fishing_reel_path, params: { token: cast["token"], perfect: true }, as: :json
      assert_response :success
      caught = response.parsed_body
      assert caught["record"]
      assert caught["perfect"]

      fish = @angler.fish_catches.sole
      assert_equal caught["key"], fish.species
      assert_operator fish.weight_grams, :>=, fish.fish.min_grams
      assert_operator fish.weight_grams, :<=, fish.fish.max_grams
      File.write(Rails.root.join("tmp/fishing-catch.json"), response.body)

      post fishing_reel_path, params: { token: cast["token"] }, as: :json
      assert_response :conflict
    end
    assert_equal 1, @angler.fish_catches.count
  end

  test "the jetty and campaign region addresses both render the map" do
    get "/map/fishing"
    assert_response :success
    assert_select ".map-panel[data-region=fishing]"
    assert_select ".overview[data-explore-focus-value=fishing]"

    campaign = create_published_campaign(region_id: 1)
    get "/map/#{campaign.region_id}"
    assert_response :success
    assert_select ".map-panel[data-region=fishing][hidden]"
  end

  test "forged and expired tokens catch nothing" do
    forged = ActiveSupport::MessageVerifier.new("not the app secret").generate(
      { "id" => SecureRandom.uuid, "species" => "octopus", "grams" => 15_000, "bite_ms" => 0, "cast_at" => 0.0 }, purpose: :cast
    )
    post fishing_reel_path, params: { token: forged }, as: :json
    assert_response :unprocessable_content

    post fishing_cast_path, params: { power: 0.5 }, as: :json
    token = response.parsed_body["token"]
    travel FishingController::CAST_TTL + 1.minute do
      post fishing_reel_path, params: { token: token }, as: :json
      assert_response :unprocessable_content
    end
    assert_empty @angler.fish_catches
  end
end
