# frozen_string_literal: true

require "test_helper"

class OnlineTrackingTest < ActionDispatch::IntegrationTest
  NOW = Time.utc(2026, 10, 6, 14, 2)

  setup { travel_to NOW }
  teardown { travel_back }

  test "a heartbeat records time on the page by route, capped at one bucket" do
    member = sign_in_as(create_user)

    7.times { post heartbeat_path, params: { path: "/shop?region=us" } }
    assert_response :no_content
    post heartbeat_path, params: { path: "/shop/items/#{SecureRandom.uuid}" }
    post heartbeat_path, params: { path: "/no/such/page" }

    rows = PageActivity.where(user: member).order(:page).pluck(:page, :bucket_at, :seconds)
    assert_equal [ [ "other", Time.utc(2026, 10, 6, 14), 60 ],
                   [ "shop#show", Time.utc(2026, 10, 6, 14), 300 ],
                   [ "shop_items#show", Time.utc(2026, 10, 6, 14), 60 ] ], rows
  end

  test "heartbeats are ignored when signed out or viewing as a member" do
    post heartbeat_path, params: { path: "/shop" }
    assert_equal 0, PageActivity.count

    member = create_user
    sign_in_as(create_user(admin: true))
    post admin_user_impersonation_path(member)
    post heartbeat_path, params: { path: "/shop" }
    assert_equal 0, PageActivity.count
  end

  test "the online tab shows members online now, per hour and by page" do
    members = Array.new(3) { create_user }
    members.each { |m| PageActivity.create!(user: m, bucket_at: Time.utc(2026, 10, 6, 14), page: "shop#show", seconds: 120) }
    PageActivity.create!(user: members[0], bucket_at: Time.utc(2026, 10, 5, 9, 10), page: "projects#show", seconds: 300)
    PageActivity.create!(user: members[1], bucket_at: Time.utc(2026, 10, 5, 9, 40), page: "projects#show", seconds: 300)
    PageActivity.create!(user: create_user(admin: true), bucket_at: Time.utc(2026, 10, 6, 14), page: "admin/stats#show", seconds: 60)

    sign_in_as(create_user(admin: true))
    get admin_stats_path(tab: "online", range: "30d")
    assert_response :success
    save_body

    assert_select "[data-testid=online-now] .tally", text: "3"
    pages = css_select(".bar-list__row").to_h { |row| [ row.at(".bar-list__label").text, row.at(".tally").text ] }
    assert_equal "10m", pages.fetch("projects#show")
    assert_equal "6m", pages.fetch("shop#show")
    assert_not pages.key?("admin/stats#show")
  end

  test "old activity is pruned" do
    member = create_user
    PageActivity.create!(user: member, bucket_at: 91.days.ago, page: "shop#show", seconds: 60)
    kept = PageActivity.create!(user: member, bucket_at: 89.days.ago, page: "shop#show", seconds: 60)

    PrunePageActivitiesJob.perform_now

    assert_equal [ kept.id ], PageActivity.pluck(:id)
  end

  private

  def save_body
    dir = Rails.root.join("tmp/screenshots")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("admin_stats_online.html"), response.body)
  end
end
