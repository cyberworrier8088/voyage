# frozen_string_literal: true

require "test_helper"

class SkillsTest < ActionDispatch::IntegrationTest
  test "the sheet shows the four abilities, the score, and what moved it" do
    user = create_user(might: 4, wits: 3, craft: 2, spirit: 1)
    project = create_shipped_project(user: user)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    sign_in_as(user)

    get skills_path

    assert_response :success

    Onboarding::ABILITIES.each do |_, name, _|
      assert_select "h3", text: name
    end

    assert_select "[role=meter]", minimum: 4
    assert_select "body", text: /Shipped/
    assert_select "body", text: /A reviewer approved your work/
  end

  test "a meter says its own value out loud" do
    user = create_user(might: 4, wits: 3, craft: 2, spirit: 1)
    sign_in_as(user)

    get skills_path

    # Nothing earned yet, so might is still the 4 chosen at the character
    # sheet, out of the first ceiling.
    assert_select "[role=meter][aria-label=Might][aria-valuenow='4'][aria-valuemax='10']"
  end

  test "the sheet says plainly when nothing has been earned" do
    sign_in_as(create_user(might: 4, wits: 3, craft: 2, spirit: 1))

    get skills_path

    assert_response :success
    assert_select "body", text: /Nothing yet\. Ship something/
  end

  # The ceiling climbs in whole steps so a notch always means one point. If it
  # rescaled to the highest score, one ability going up would shrink another's
  # meter.
  test "the ability ceiling always leaves headroom" do
    assert_equal 10, Onboarding.ability_ceiling({ might: 4, wits: 1 })
    assert_equal 20, Onboarding.ability_ceiling({ might: 10, wits: 1 })
    assert_equal 20, Onboarding.ability_ceiling({ might: 11, wits: 1 })
  end

  # --- Standing ------------------------------------------------------------

  test "the next rank and the distance to it are both shown" do
    user = create_user
    Award.grant!(user: user, kind: :granted, coins: 40, reason: "Helped at the workshop.")
    sign_in_as(user)

    get skills_path

    assert_select "body", text: /Squire/, count: 0, message: "40 coins is past Squire"
    assert_select "body", text: /Knight/
    assert_select "body", text: /50 to go/
  end

  # A bar pinned at full forever says "still in progress", which is the wrong
  # sentence at the end of the track.
  test "the top of the track is drawn as a state, not a full bar" do
    user = create_user
    Award.grant!(user: user, kind: :granted, coins: 1_000, reason: "A whole season of it.")
    sign_in_as(user)

    get skills_path

    assert_select "body", text: /Legend/
    assert_select "body", text: /Top of the track/
    assert_select "[aria-label^='Progress to']", count: 0
  end

  test "the sheet is yours and needs signing in" do
    get skills_path

    assert_response :redirect
  end
end
