# frozen_string_literal: true

require "test_helper"

class CoinsTest < ActionDispatch::IntegrationTest
  test "the page shows standing and what moved it" do
    user = create_user
    project = create_shipped_project(user: user)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    sign_in_as(user)

    get coins_path

    assert_response :success
    assert_select "body", text: /Shipped/
    assert_select "body", text: /A reviewer approved your work/
  end

  test "the page says plainly when nothing has been earned" do
    sign_in_as(create_user)

    get coins_path

    assert_response :success
    assert_select "body", text: /Nothing yet\. Ship something/
  end

  # --- Standing ------------------------------------------------------------

  test "the next rank and the distance to it are both shown" do
    user = create_user
    LedgerEntry.grant!(user: user, kind: :granted, coins: 40, reason: "Helped at the workshop.")
    sign_in_as(user)

    get coins_path

    assert_select "body", text: /Squire/, count: 0, message: "40 coins is past Squire"
    assert_select "body", text: /Knight/
    assert_select "body", text: /50 to go/
  end

  # A bar pinned at full forever says "still in progress", which is the wrong
  # sentence at the end of the track.
  test "the top of the track is drawn as a state, not a full bar" do
    user = create_user
    LedgerEntry.grant!(user: user, kind: :granted, coins: 1_000, reason: "A whole season of it.")
    sign_in_as(user)

    get coins_path

    assert_select "body", text: /Legend/
    assert_select "body", text: /Top of the track/
    assert_select "[aria-label^='Progress to']", count: 0
  end

  test "the page is yours and needs signing in" do
    get coins_path

    assert_response :redirect
  end
end
