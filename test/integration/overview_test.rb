# frozen_string_literal: true

require "test_helper"

# The signed-in home screen and the three pages its rail opens onto.
#
# The thing worth defending here is that there is only one copy of each of
# those pages. The rail loads them into a dialog through a Turbo frame and the
# fullscreen control is a link to the same address, so the modal and the page
# cannot disagree about what an inventory looks like — they are the same
# render. Everything below is an assertion about that arrangement holding.
class OverviewTest < ActionDispatch::IntegrationTest
  DESTINATIONS = %w[Inventory Skills Leaderboard].freeze

  setup do
    @user = create_user(name: "Cornifer")
    sign_in_as(@user)
  end

  test "the overview greets whoever is signed in over the map" do
    get root_path

    assert_response :success
    assert_select ".overview img.overview__map"
    assert_select ".overview__hail h1", text: "The Marchlands"
    assert_select ".overview__hail", text: /Cornifer/
  end

  test "the rail opens onto the three, by name and by address" do
    get root_path

    DESTINATIONS.zip([ inventory_path, skills_path, leaderboard_path ]).each do |name, path|
      assert_select "nav.rail a[href=?]", path do
        # The name is real text in the key rather than an `aria-label` on it,
        # so the string a screen reader announces is the string everyone else
        # is reading. Assert it as text and the two cannot drift apart.
        assert_select ".rail__name", text: name
      end
    end
  end

  # The dialog is an enhancement. Nothing in the markup aims these keys at the
  # frame — hud_controller.js does that on connect — so a browser that never
  # runs it follows three plain links to three real pages.
  test "the rail is plain links until JavaScript makes them a dialog" do
    get root_path

    assert_select "nav.rail a[data-turbo-frame]", count: 0
    assert_select "nav.rail a[data-hud-target=?]", "key", count: 3
    assert_select "dialog.hud turbo-frame[id=?]", Ui::HudComponent::FRAME
  end

  test "each destination stands on its own as a page" do
    [ inventory_path, skills_path, leaderboard_path ].zip(DESTINATIONS).each do |path, name|
      get path

      assert_response :success
      assert_select "h2", text: /#{name}/
      # No way out of a dialog it is not in. A page carrying a close button
      # would be a control that does nothing.
      assert_select "a[data-turbo-frame=?]", "_top", count: 0
      assert_select "[data-action=?]", "hud#close", count: 0
    end
  end

  # Asked for through the frame, the same route comes back wearing the modal's
  # two controls. Same action, same view, same panel: only the chrome differs.
  test "each destination fills the dialog when the frame asks for it" do
    [ inventory_path, skills_path, leaderboard_path ].each do |path|
      get path, headers: { "Turbo-Frame" => Ui::HudComponent::FRAME }

      assert_response :success
      # The frame id has to match the one in the dialog or nothing errors: the
      # click just navigates the whole page and the modal never opens.
      assert_select "turbo-frame[id=?]", Ui::HudComponent::FRAME
      # Fullscreen points at the address being displayed, which is what makes
      # expanding the panel *become* the page rather than open a copy of it.
      assert_select "a[href=?][data-turbo-frame=?]", path, "_top"
      assert_select "[data-action=?]", "hud#close"
    end
  end

  # A frame header naming somebody else's frame is not ours to answer with
  # modal chrome.
  test "another frame's request does not get the dialog's controls" do
    get inventory_path, headers: { "Turbo-Frame" => "something-else" }

    assert_response :success
    assert_select "a[data-turbo-frame=?]", "_top", count: 0
  end

  test "the three are behind the sign-in gate like everything else" do
    delete sign_out_path

    [ inventory_path, skills_path, leaderboard_path ].each do |path|
      get path

      assert_redirected_to root_path
    end
  end
end
