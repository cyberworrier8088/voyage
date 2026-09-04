# frozen_string_literal: true

require "test_helper"

# The signed-in home screen and the three pages the sidebar leads to.
# Inventory/Leaderboard are plain pages (not dialogs over the map), each with
# a real URL, so these tests check the sidebar links to the real addresses
# and each page stands up on its own.
class OverviewTest < ActionDispatch::IntegrationTest
  DESTINATIONS = %w[Inventory Leaderboard].freeze

  setup do
    # Veteran user so every sidebar link is unlocked; locking is tested elsewhere.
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
        # Name is real text, not aria-label, so it can't drift from what's displayed.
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
      # A way back on the page itself, for anyone who arrived by deep link.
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
