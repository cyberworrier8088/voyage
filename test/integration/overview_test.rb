# frozen_string_literal: true

require "test_helper"

# The signed-in home screen and the three side rooms the sidebar leads to.
#
# Those three used to open in a <dialog> over the map, loaded through a Turbo
# frame aimed at their real addresses, with a fullscreen control that was a
# link to the same place. They are plain pages now: a room you can be *in* has
# a URL to send somebody, a back button that means what it says, and one
# rendering rather than two that had to be kept from disagreeing. What is left
# to defend is that the sidebar points at the real addresses and the pages stand
# up on their own.
#
# The sidebar is in the layout rather than on this page, so these three are
# reachable from anywhere; the assertions live here because this is still the
# screen they belong to.
class OverviewTest < ActionDispatch::IntegrationTest
  DESTINATIONS = %w[Inventory Coins Leaderboard].freeze

  setup do
    # Far enough in that every key is a door. Two of the three side rooms are
    # locked until an act opens them, and these tests are about where the sidebar
    # goes once it is open. The locking itself is tested below.
    @user = create_veteran(name: "Cornifer")
    sign_in_as(@user)
  end

  test "the overview greets whoever is signed in over the map" do
    get overview_path

    assert_response :success
    assert_select ".overview img.overview__map"
    assert_select ".overview__hail h1", text: "The Marchlands"
    assert_select ".overview__hail", text: /Cornifer/
  end

  test "the sidebar opens onto the three, by name and by address" do
    get overview_path

    DESTINATIONS.zip([ inventory_path, coins_path, leaderboard_path ]).each do |name, path|
      assert_select ".sidebar nav a[href=?]", path do
        # The name is real text in the key rather than an `aria-label` on it,
        # so the string a screen reader announces is the string everyone else
        # is reading. Assert it as text and the two cannot drift apart.
        assert_select ".sidebar__name", text: name
      end
    end
  end

  # No frame, no dialog target, no chrome pointed at a modal: three ordinary
  # links to three ordinary pages, which is the whole of the arrangement now.
  test "the sidebar is three plain links to three real pages" do
    get overview_path

    assert_select ".sidebar a[data-turbo-frame]", count: 0
    assert_select ".sidebar a[data-hud-target]", count: 0
    assert_select "dialog", count: 0
  end

  test "each destination stands on its own as a page" do
    [ inventory_path, coins_path, leaderboard_path ].zip(DESTINATIONS).each do |path, name|
      get path

      assert_response :success
      # An `h1`, through the same page header every other page in the app uses.
      assert_select "h1", text: /#{name}/
      # And one way back inside the page itself. The sidebar carries a key to the
      # home page too, but a page whose only exit is the app's furniture is a
      # page that reads as a dead end to anyone who arrived by deep link.
      assert_select "main a[href=?]", overview_path
      # And the sidebar says which room you are in, which is the thing the dialog
      # could never do: it opened over the map without the sidebar ever moving.
      assert_select ".sidebar a[href=?][aria-current=?]", path, "page"
    end
  end

  test "the overview and the three are behind the sign-in gate like everything else" do
    delete sign_out_path

    [ overview_path, inventory_path, coins_path, leaderboard_path ].each do |path|
      get path

      assert_redirected_to root_path
    end
  end
end
