# frozen_string_literal: true

require "test_helper"

class PwaManifestTest < ActionDispatch::IntegrationTest
  test "the layout links an installable manifest" do
    get root_path
    assert_select "link[rel=manifest][href=?]", pwa_manifest_path(format: :json)

    get pwa_manifest_path(format: :json)
    assert_response :success

    manifest = JSON.parse(response.body)
    assert_equal Keep::NAME, manifest["name"]
    assert_equal "standalone", manifest["display"]
    assert_equal "/", manifest["start_url"]

    path = Rails.root.join("tmp/screenshots/pwa-manifest.json")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, response.body)
  end
end
