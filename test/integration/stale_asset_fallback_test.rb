# frozen_string_literal: true

require "test_helper"

class StaleAssetFallbackTest < ActionDispatch::IntegrationTest
  def current_path = Rails.application.assets.resolver.resolve("tailwind.css")

  test "a stylesheet with another build's digest gets the current stylesheet, uncached" do
    get "/assets/tailwind-00000000.css"

    assert_response :ok
    assert_match %r{\Atext/css}, response.media_type
    assert_equal "no-store", response.headers["cache-control"]
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.binwrite(Rails.root.join("tmp/screenshots/stale_asset_fallback.css"), response.body)
  end

  test "the current digest keeps its cache header" do
    get current_path

    assert_response :ok
    assert_includes response.headers["cache-control"], "max-age="
  end

  test "an unknown asset still answers 404" do
    get "/assets/nothing-here-00000000.css"

    assert_response :not_found
  end
end
