# frozen_string_literal: true

require "application_system_test_case"

class CircuitsTest < ApplicationSystemTestCase
  setup do
    @ada = connected_user(name: "Ada", username: "ada")
    @bex = connected_user(name: "Bex", username: "bex")
    @cai = connected_user(name: "Cai", username: "cai")
  end

  # The page-transition curtain is switched off so clicks and screenshots never land mid-transition.
  def sign_in_as(user)
    super
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
    user
  end

  test "a maker forms a circuit and a friend joins by code" do
    sign_in_as(@ada)
    visit circuit_path
    fill_in "Circuit name", with: "The Night Shift"
    click_on "Start circuit"

    assert_selector ".circuit-ring__seat", count: 4, visible: :all
    code = find("[data-testid=join-code]").text
    assert_match(/\A[A-Z2-9]{6}\z/, code)
    screenshot "circuit-forming"

    sign_in_as(@bex)
    visit circuit_path
    find("label", text: "Join one").click
    fill_in "Join code", with: code.downcase
    click_on "Join circuit"

    assert_text(/days? left this week/)
    assert_selector ".circuit-ring__node", count: 2
    assert_selector ".circuit-ring__edge", count: 1, visible: :all
    assert_selector ".circuit-members__row", text: "@ada"
    assert_selector ".circuit-members__row", text: "@bex"
    screenshot "circuit-ring"
  end

  test "an expired invitation shows as expired and cannot be accepted" do
    circuit = create_circuit(@ada)
    circuit.invitations.create!(inviter: @ada, invitee: @bex, expires_at: 1.hour.ago)

    sign_in_as(@bex)
    visit circuit_path

    within("[aria-label='Invitations for you']") do
      assert_text "The Night Shift"
      assert_text "Expired"
      assert_no_button "Accept"
    end
    screenshot "circuit-invite-expired"
  end

  test "a live invitation can be accepted" do
    circuit = create_circuit(@ada)
    circuit.invitations.create!(inviter: @ada, invitee: @bex, expires_at: 2.days.from_now)

    sign_in_as(@bex)
    visit circuit_path
    click_on "Accept"

    assert_selector ".circuit-ring__node", count: 2
  end

  test "leaving puts the circuit back to forming" do
    create_circuit(@ada, @bex)

    sign_in_as(@bex)
    visit circuit_path
    assert_selector ".circuit-ring__node", count: 2
    assert_no_button "Delete circuit"
    accept_confirm { click_on "Leave circuit" }

    assert_field "Circuit name"

    sign_in_as(@ada)
    visit circuit_path
    assert_selector ".circuit-ring__seat", count: 4, visible: :all
  end

  test "the last member deletes the circuit and its open invitations close" do
    circuit = create_circuit(@ada)
    circuit.invitations.create!(inviter: @ada, invitee: @bex, expires_at: 2.days.from_now)

    sign_in_as(@ada)
    visit circuit_path
    assert_no_button "Leave circuit"
    screenshot "circuit-delete-button"
    accept_confirm { click_on "Delete circuit" }

    assert_text "Deleted The Night Shift"
    assert_field "Circuit name"
    assert circuit.reload.dissolved?
    assert circuit.invitations.all?(&:cancelled?)

    sign_in_as(@bex)
    visit circuit_path
    assert_no_selector "[aria-label='Invitations for you']"
  end

  test "other people see a member's circuit and streak on their profile" do
    circuit = create_circuit(@ada, @bex)
    week = circuit.weeks.create!(starts_on: CircuitWeek.current_starts_on - 7, status: :completed,
                                 coins_per_member: 5, settled_at: Time.current)
    [ @ada, @bex ].each { |u| week.members.create!(user: u, approved_at: Time.current, logged_at: Time.current) }
    circuit.recount_streak!
    create_circuit(@cai, name: "Solo Run")

    sign_in_as(@cai)
    visit profile_path(username: "ada")
    within("[data-testid=profile-circuit]") do
      assert_text "The Night Shift"
      assert_text "@bex"
      assert_text "1 week"
    end
    screenshot "circuit-on-profile"

    sign_in_as(@ada)
    visit profile_path(username: "cai")
    within("[data-testid=profile-circuit]") do
      assert_text "Solo Run"
      assert_text "0 weeks"
    end
  end

  test "the ring colours members grey, blue and gold" do
    circuit = create_circuit(@ada, @bex, @cai)
    week = circuit.current_week!
    week.members.find_by(user: @ada).update!(logged_seconds: 6 * 3600, logged_at: Time.current,
                                              refreshed_at: Time.current)
    week.members.find_by(user: @bex).update!(logged_seconds: 7 * 3600, logged_at: Time.current,
                                              approved_seconds: 5 * 3600, approved_at: Time.current,
                                              refreshed_at: Time.current)
    week.members.find_by(user: @cai).update!(logged_seconds: 2 * 3600, refreshed_at: Time.current)

    done = circuit.weeks.create!(starts_on: week.starts_on - 14, status: :completed, coins_per_member: 5,
                                 settled_at: Time.current)
    [ @ada, @bex, @cai ].each { |u| done.members.create!(user: u, approved_at: Time.current, logged_at: Time.current) }
    missed = circuit.weeks.create!(starts_on: week.starts_on - 7, status: :missed, coins_per_member: 5)
    [ @ada, @bex, @cai ].each { |u| missed.members.create!(user: u) }
    circuit.recount_streak!

    sign_in_as(@cai)
    visit circuit_path

    assert_selector ".circuit-ring__node--blue", count: 1
    assert_selector ".circuit-ring__node--gold", count: 1
    assert_selector ".circuit-ring__node--grey", count: 1
    assert_selector ".circuit-ring__edge--blue", count: 1, visible: :all
    assert_selector ".circuit-ring__edge--grey", count: 2, visible: :all
    assert_selector ".circuit-members__row[data-state=gold]", text: "5.0h approved"
    assert_selector ".circuit-members__row[data-state=grey]", text: "2.0h of 5.0h"
    assert_text "15 coins each"
    assert_selector ".circuit-ring__node--gold .circuit-ring__sparkle", count: 2, visible: :all
    assert_selector ".circuit-sky.has-shader > canvas.circuit-sky__canvas"
    screenshot "circuit-ring-states"

    click_on "History"
    assert_text "Completed"
    assert_text "Missed"
  end

  test "an admin sees the stats and changes the payout" do
    admin = create_user(admin: true, username: "quirrel")
    circuit = create_circuit(@ada, @bex, name: "Lantern Bearers")
    week = circuit.weeks.create!(starts_on: CircuitWeek.current_starts_on - 7, status: :completed, coins_per_member: 5)
    [ @ada, @bex ].each do |u|
      week.members.create!(user: u, approved_at: Time.current, logged_at: Time.current)
      LedgerEntry.grant!(user: u, kind: :circuit_completed, source: week, coins: 10)
    end
    circuit.recount_streak!

    sign_in_as(admin)
    visit admin_circuits_path

    assert_text "Lantern Bearers"
    assert_selector ".stat", text: /coins paid/i
    assert_selector ".stat", text: "20"
    assert_selector ".stat", text: "100%"
    fill_in "Coins per member", with: 8
    fill_in "Hours a week", with: 4.5
    click_on "Save circuit settings"

    assert_field "Coins per member", with: "8"
    assert_equal 8, Setting.current.circuit_coins_per_member
    assert_equal 16_200, Setting.current.circuit_threshold_seconds
    screenshot "admin-circuits"
  end
end
