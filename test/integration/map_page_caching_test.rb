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

  test "the map page preloads exactly the images and controllers it uses, by the same URLs" do
    report = {}
    { "signed-out" => nil, "signed-in" => create_veteran(username: "viewer") }.each do |label, user|
      sign_in_as(user) if user
      get "/home"
      assert_response :success

      used_images = css_select(".map-stage__zoom image[href^='/map3/']").map { |image| image["href"] }
      used_images << css_select("[data-water-shore-value]").first["data-water-shore-value"]
      preloaded_images = css_select("link[rel=preload][as=image]").map { |link| link["href"] }
      assert_equal used_images.uniq.sort, preloaded_images.sort

      imports = JSON.parse(css_select("script[type=importmap]").first.text)["imports"]
      used_controllers = css_select("[data-controller]").flat_map { |node| node["data-controller"].split }.uniq
      preloaded_modules = css_select("link[rel=modulepreload]").map { |link| link["href"] }
      assert_equal preloaded_modules.uniq, preloaded_modules
      assert_operator response.body.index('type="importmap"'), :<, response.body.index('rel="modulepreload"'),
                      "a module preload before the import map makes the browser ignore the map"
      preloaded_controllers = imports.select { |name, url| name.end_with?("_controller") && preloaded_modules.include?(url) }.keys
      preloaded_controllers.each do |name|
        assert_includes used_controllers, name.delete_prefix("controllers/").delete_suffix("_controller").tr("_", "-")
      end
      %w[controllers controllers/application controllers/explore_controller controllers/map_zoom_controller
         controllers/water_controller controllers/weather_controller].each do |name|
        assert_includes preloaded_modules, imports.fetch(name), "#{name} is not preloaded for #{label}"
      end
      (preloaded_modules - imports.values).each { |url| flunk "#{url} is preloaded but is not in the importmap" }

      report[label] = { images: preloaded_images, modules: preloaded_modules }
    end
    assert_operator report["signed-in"][:modules].size, :>, report["signed-out"][:modules].size
    File.write(Rails.root.join("tmp/home-preloads.json"), JSON.pretty_generate(report))
  end
end
