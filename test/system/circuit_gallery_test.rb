# frozen_string_literal: true

require "application_system_test_case"

# Renders every circuit page state to tmp/screenshots/circuit-gallery/ for visual review.
class CircuitGalleryTest < ApplicationSystemTestCase
  setup do
    @users = %w[ada bex cai dov eli fen].map { |name| connected_user(name: name.capitalize, username: name) }
    @ada, @bex, @cai, @dov, @eli, @fen = @users
  end

  def sign_in_as(user)
    super
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
    user
  end

  test "five members with mixed states, a member who left and every past week result" do
    circuit = create_circuit(@ada, @bex, @cai, @dov, @eli, @fen)
    week = circuit.current_week!
    set_hours(week, @ada, logged: 6, approved: 5)
    set_hours(week, @bex, logged: 5.5)
    set_hours(week, @cai, logged: 2)
    set_hours(week, @dov, logged: 7, approved: 6)
    set_hours(week, @eli, logged: 0)
    circuit.leave!(@fen)

    past_week(circuit, week, 1, :pending, gold: [ @ada, @bex, @cai ], blue: [ @dov, @eli ], left: [ @fen ])
    past_week(circuit, week, 2, :completed, gold: @users)
    past_week(circuit, week, 3, :completed, gold: @users)
    past_week(circuit, week, 4, :missed, gold: [ @ada ], blue: [ @bex ], grey: [ @cai, @dov, @eli, @fen ])
    circuit.recount_streak!

    sign_in_as(@ada)
    visit circuit_path
    assert_selector ".circuit-ring__node", count: 5
    shoot "01-five-members-mixed"
    shoot "02-five-members-mobile", width: 390

    click_on "History"
    shoot "01b-history-tab"
  end

  test "three members all gold, with sent invitations" do
    circuit = create_circuit(@ada, @bex, @cai)
    week = circuit.current_week!
    [ @ada, @bex, @cai ].each { |u| set_hours(week, u, logged: 6, approved: 5.5) }
    past_week(circuit, week, 1, :completed, gold: [ @ada, @bex, @cai ])
    circuit.recount_streak!
    circuit.invitations.create!(inviter: @ada, invitee: @dov, expires_at: 3.days.from_now)
    circuit.invitations.create!(inviter: @bex, invitee: @eli, expires_at: 5.hours.from_now)

    sign_in_as(@ada)
    visit circuit_path
    assert_selector ".circuit-ring__node--gold", count: 3
    shoot "03-three-all-gold"

    click_on "Invite"
    shoot "03b-invite-tab"
  end

  test "forming, just one member" do
    create_circuit(@ada)

    sign_in_as(@ada)
    visit circuit_path
    assert_selector ".circuit-ring__seat", count: 4, visible: :all
    shoot "07-forming"
  end

  test "four members, everyone blue" do
    circuit = create_circuit(@ada, @bex, @cai, @dov)
    week = circuit.current_week!
    [ @ada, @bex, @cai, @dov ].each { |u| set_hours(week, u, logged: 5) }

    sign_in_as(@ada)
    visit circuit_path
    assert_selector ".circuit-ring__node--blue", count: 4
    shoot "04-four-all-blue"
  end

  test "no circuit, Hackatime not connected, with a live and an expired invitation" do
    stranger = create_user(name: "Gil", username: "gil")
    live = create_circuit(@ada, @bex)
    live.invitations.create!(inviter: @ada, invitee: stranger, expires_at: 2.days.from_now)
    old = create_circuit(@cai, @dov, name: "Lantern Bearers")
    old.invitations.create!(inviter: @cai, invitee: stranger, expires_at: 2.days.ago)

    sign_in_as(stranger)
    visit circuit_path
    assert_button "Connect Hackatime"
    shoot "05-no-circuit-invites-no-hackatime"
  end

  test "profile card" do
    circuit = create_circuit(@ada, @bex, @cai)
    week = circuit.current_week!
    past_week(circuit, week, 1, :pending, gold: [ @ada, @bex ], blue: [ @cai ])
    past_week(circuit, week, 2, :completed, gold: [ @ada, @bex, @cai ])
    circuit.recount_streak!

    sign_in_as(@ada)
    visit profile_path(username: "ada")
    assert_text "The Night Shift"
    shoot "06-profile-card"
  end

  private

  def set_hours(week, user, logged:, approved: nil)
    now = Time.current
    week.members.find_by(user: user).update!(
      logged_seconds: (logged * 3600).to_i, logged_at: logged >= 5 ? now : nil,
      approved_seconds: ((approved || 0) * 3600).to_i, approved_at: approved ? now : nil,
      refreshed_at: now
    )
  end

  def past_week(circuit, current, weeks_ago, status, gold: [], blue: [], grey: [], left: [])
    week = circuit.weeks.create!(starts_on: current.starts_on - (7 * weeks_ago), status: status,
                                 coins_per_member: 5, settled_at: status == :completed ? Time.current : nil)
    now = Time.current
    gold.each { |u| week.members.create!(user: u, logged_at: now, approved_at: now, logged_seconds: 21_600, approved_seconds: 18_000) }
    blue.each { |u| week.members.create!(user: u, logged_at: now, logged_seconds: 19_800) }
    grey.each { |u| week.members.create!(user: u, logged_seconds: 3_600) }
    left.each { |u| week.members.create!(user: u, left_at: now) }
    week
  end

  def shoot(name, width: 1400)
    page.driver.browser.manage.window.resize_to(width, 1100)
    height = page.evaluate_script("Math.max(document.documentElement.scrollHeight, document.body.scrollHeight)")
    page.driver.browser.manage.window.resize_to(width, [ height + 40, 1100 ].max)
    screenshot "circuit-gallery/#{name}"
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end
end
