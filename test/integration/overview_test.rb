# frozen_string_literal: true

require "test_helper"

class OverviewTest < ActionDispatch::IntegrationTest
  DESTINATIONS = %w[Inventory Leaderboard].freeze

  setup do
    @user = create_veteran(name: "Cornifer")
    sign_in_as(@user)
  end

  test "the overview greets whoever is signed in over the map" do
    get overview_path

    assert_response :success
    assert_select ".overview svg.overview__stage-svg"
    assert_select ".overview__hail h1", text: "The Marchlands"
    assert_select ".overview__hail", text: /Cornifer/
  end

  test "the sidebar opens the three pages, by name and by address" do
    get overview_path

    DESTINATIONS.zip([ inventory_path, leaderboard_path ]).each do |name, path|
      assert_select ".sidebar nav a[href=?]", path do
        assert_select ".sidebar__name", text: name
      end
    end
  end

  test "the sidebar is three plain links to three real pages" do
    get overview_path

    assert_select ".sidebar a[data-turbo-frame]", count: 0
    assert_select ".sidebar a[data-hud-target]", count: 0
    assert_select "dialog", count: 0
  end

  test "each destination stands on its own as a page" do
    [ inventory_path, leaderboard_path ].zip(DESTINATIONS).each do |path, name|
      get path

      assert_response :success
      assert_select "h1", text: /#{name}/
      assert_select "main a[href=?]", overview_path
      assert_select ".sidebar a[href=?][aria-current=?]", path, "page"
    end
  end

  test "the overview and the three are behind the sign-in gate like everything else" do
    delete sign_out_path

    [ overview_path, inventory_path, leaderboard_path ].each do |path|
      get path

      assert_redirected_to root_path
    end
  end
end
