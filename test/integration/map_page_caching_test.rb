# frozen_string_literal: true

require "test_helper"

class MapPageCachingTest < ActionDispatch::IntegrationTest
  test "files in public without a digest are cached briefly, so replaced art shows up" do
    get "/map3/islets.svg"
    assert_response :success
    assert_equal PublicFileCache::HEADER, response.headers["cache-control"]
    File.write(Rails.root.join("tmp/public-file-cache-headers.json"), response.headers.to_h.to_json)
  end

  test "the map page opts out of Turbo's cached preview" do
    sign_in_as(create_user(username: "ash"))
    get overview_path
    assert_select "meta[name=turbo-cache-control][content=no-preview]"
  end
end
