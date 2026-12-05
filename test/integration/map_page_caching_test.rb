# frozen_string_literal: true

require "test_helper"

class MapPageCachingTest < ActionDispatch::IntegrationTest
  test "files in public without a digest are cached briefly, so replaced art shows up" do
    get "/map3/islets.svg"
    assert_response :success
    assert_equal PublicFileCache::HEADER, response.headers["cache-control"]
    File.write(Rails.root.join("tmp/public-file-cache-headers.json"), response.headers.to_h.to_json)
  end

  test "a file requested with its current content digest is cached for a year" do
    get WorldMap.versioned("/map3/islets.svg")
    assert_response :success
    assert_equal Rails.application.config.public_file_server.headers["cache-control"], response.headers["cache-control"]
  end

  test "a file requested with an outdated digest is cached briefly" do
    get "/map3/islets.svg?v=00000000"
    assert_response :success
    assert_equal PublicFileCache::HEADER, response.headers["cache-control"]
  end

  test "the map page links every island image by its content digest" do
    get "/home"
    assert_response :success
    hrefs = css_select("image.map-art").map { |image| image["href"] }
    assert_equal WorldMap.layers.size, hrefs.size
    hrefs.each { |href| assert_equal WorldMap.versioned(href.split("?").first), href }
    File.write(Rails.root.join("tmp/map-art-hrefs.json"), hrefs.to_json)
  end
end
