# frozen_string_literal: true

require "test_helper"

class SitemapTest < ActionDispatch::IntegrationTest
  setup { Rails.cache.clear }

  test "the sitemap lists public profiles and projects and leaves out hidden ones" do
    member = create_user(username: "sitemapmember")
    project = create_project(user: member)
    suspended = create_user(username: "sitemapsuspended")
    hidden_project = create_project(user: suspended)
    suspended.suspend!

    get sitemap_path
    assert_response :success
    assert_equal "application/xml", response.media_type
    File.write(Rails.root.join("tmp/sitemap.xml"), response.body)

    locs = Nokogiri::XML(response.body).remove_namespaces!.xpath("//loc").map(&:text)
    assert_includes locs, root_url
    assert_includes locs, profile_url(member.username)
    assert_includes locs, project_url(project)
    assert_not_includes locs, project_url(hidden_project)
    assert_not_includes locs, profile_url(suspended.username)
  end

  test "robots.txt points crawlers at the sitemap and away from staff pages" do
    get "/robots.txt"
    assert_response :success
    assert_includes response.body, "Sitemap: #{sitemap_url}"
    assert_includes response.body, "Disallow: /admin"
  end
end
