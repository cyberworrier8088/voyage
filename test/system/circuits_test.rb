# frozen_string_literal: true

require "application_system_test_case"

class CircuitsTest < ApplicationSystemTestCase
  setup do
    @ada = connected_user(name: "Ada", username: "ada")
    @bex = connected_user(name: "Bex", username: "bex")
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
    find("[role=tab]", text: "Join").click
    fill_in "Join code", with: code.downcase
    click_on "Join circuit"

    assert_text(/days? left this week/)
    assert_selector ".circuit-ring__node", count: 2
    assert_selector ".circuit-ring__edge", count: 1, visible: :all
    screenshot "circuit-ring"
    find("[role=tab]", text: "Members").click
    assert_selector ".circuit-members__row", text: "@ada"
    assert_selector ".circuit-members__row", text: "@bex"
    screenshot "circuit-members"

    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit circuit_path
    find("button[aria-label='How circuits work']").click
    assert_text "approved hours that week total 50 or more"
    screenshot "circuit-how-phone"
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
    find("[role=tab]", text: "Members").click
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
    find("[role=tab]", text: "Invite").click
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

  [ [ 1280, 720 ], [ 390, 844 ] ].each do |width, height|
    test "the last member deletes the circuit from the journal on the home page at #{width}px" do
      circuit = create_circuit(@ada)
      3.times do |i|
        invitee = connected_user(name: "Guest #{i}", username: "guest#{i}")
        circuit.invitations.create!(inviter: @ada, invitee: invitee, expires_at: 2.days.from_now)
      end

      sign_in_as(@ada)
      page.current_window.resize_to(width, height)
      visit overview_path
      if width < 1024
        click_on "Open journal"
        find("[role=tab]", text: "Circuit").click
      else
        find(".home-book__cover").click
      end
      find("#home-book-page-circuit [role=tab]", text: "Invite").click
      screenshot "circuit-invite-in-journal-#{width}"
      accept_confirm { click_on "Delete circuit" }

      assert_text "Deleted The Night Shift"
      assert_field "Circuit name"
      assert circuit.reload.dissolved?
      screenshot "circuit-deleted-from-journal-#{width}"
    end
  end

  test "an admin sees the stats and changes the threshold" do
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
    assert_no_field "Coins per member"
    fill_in "Hours a week", with: 4.5
    click_on "Save"

    assert_field "Hours a week", with: "4.5"
    assert_equal 16_200, Setting.current.reload.circuit_threshold_seconds
    screenshot "admin-circuits"
  end
end
