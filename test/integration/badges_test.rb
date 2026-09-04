# frozen_string_literal: true

require "test_helper"

class BadgesTest < ActionDispatch::IntegrationTest
  # --- Earning -------------------------------------------------------------

  test "shipping earns the first badge, once" do
    project = create_shipped_project
    user = project.user

    assert user.badges.exists?(key: "first_ship")

    Badges.refresh!(user)

    assert_equal 1, user.badges.where(key: "first_ship").count
  end

  test "the rare ones need more than turning up" do
    user = create_shipped_project.user

    assert_not user.badges.exists?(key: "approved")
    assert_not user.badges.exists?(key: "five_ships")
  end

  test "approval earns the badge for it" do
    project = create_shipped_project
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)

    assert project.user.badges.exists?(key: "approved")
  end

  test "a thirty-day run earns the only legendary one" do
    user = create_user
    Setting.current.update!(default_hackatime_start_on: nil)
    30.times { |n| ActivityDay.record!(user: user, on: user.today - n, seconds: 2.hours.to_i) }

    Streaks::Recount.call(user)

    assert user.badges.exists?(key: "streak_30")
    assert_equal 1, Badges::CATALOGUE.count { |entry| entry.rarity == :legendary },
                 "the tier means nothing the moment a second thing wears it"
  end

  test "every badge in the catalogue has a condition written in words" do
    Badges::CATALOGUE.each do |entry|
      assert entry.condition.present?, "#{entry.key} has no condition on its locked slot"
      assert_includes Badges::RARITIES, entry.rarity
      assert entry.glyph.present?
    end
  end

  # --- The grid ------------------------------------------------------------

  test "the grid shows every badge, locked ones included, with what opens them" do
    sign_in_as(create_shipped_project.user)

    get inventory_path

    assert_response :success

    Badges::CATALOGUE.each do |entry|
      assert_select "h3", text: entry.name
    end

    # Held, so its rarity shows. Locked, so its condition does.
    assert_select ".slot--common", minimum: 1
    assert_select ".slot--locked", minimum: 1
    assert_select "body", text: /Ship five submissions/
  end

  # Hiding what has not been earned is obstruction, and a rarity on a slot you
  # do not hold turns the grid into a ranking of what you are missing.
  test "a locked slot shows its condition and not its rarity" do
    sign_in_as(create_user)

    get inventory_path

    assert_select ".slot--locked", count: Badges::CATALOGUE.size
    assert_select ".slot--legendary", count: 0
    assert_select "body", text: /Keep a streak going for thirty days/
  end

  # --- Pinning -------------------------------------------------------------

  test "a participant chooses what other people see" do
    user = create_shipped_project.user
    badge = user.badges.find_by(key: "first_ship")
    sign_in_as(user)

    post pin_badge_path(badge)

    assert badge.reload.pinned?

    delete unpin_badge_path(badge)

    assert_not badge.reload.pinned?
  end

  # Quietly unpinning something somebody chose is worse than saying the shelf
  # is full.
  test "the shelf holds three and says so rather than bumping one" do
    user = create_user
    held = Badges::KEYS.first(Badge::PIN_LIMIT + 1).map { |key| user.badges.create!(key: key) }
    sign_in_as(user)

    held.each { |badge| post pin_badge_path(badge) }

    assert_equal Badge::PIN_LIMIT, user.badges.pinned.count
    assert_not held.last.reload.pinned?
    assert_match(/Unpin one first/, flash[:alert])
  end

  test "nobody can pin somebody else's badge" do
    stranger = create_shipped_project.user
    badge = stranger.badges.first
    sign_in_as(create_user)

    post pin_badge_path(badge)

    assert_response :not_found
    assert_not badge.reload.pinned?
  end

  test "a badge is earned once and cannot be earned twice" do
    user = create_user
    user.badges.create!(key: "first_ship")

    assert_raises(ActiveRecord::RecordInvalid) { user.badges.create!(key: "first_ship") }
  end

  test "a badge outside the catalogue is not a badge" do
    assert_not create_user.badges.new(key: "invented").valid?
  end

  # --- Campaign badges -----------------------------------------------------

  test "a campaign badge key is valid while the campaign exists, and no further" do
    campaign = create_published_campaign
    user = create_user

    assert user.badges.create!(key: campaign.badge_key).persisted?
    assert_not create_user.badges.new(key: "campaign_999999").valid?
  end

  test "the grid shows published campaign badges, and a held one survives unpublishing" do
    campaign = create_published_campaign
    user = create_user
    user.badges.create!(key: campaign.badge_key)
    sign_in_as(user)

    get inventory_path
    assert_select "h3", text: "Roadwalker"

    campaign.unpublish!
    get inventory_path
    assert_select "h3", text: "Roadwalker"

    # Someone who never earned it sees no slot for an unpublished campaign.
    sign_in_as(create_user)
    get inventory_path
    assert_select "h3", text: "Roadwalker", count: 0
  end
end
