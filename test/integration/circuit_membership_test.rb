# frozen_string_literal: true

require "test_helper"

# Ways membership could go wrong: rejoining in the same week leaving the member uncounted, and a join that
# loaded the circuit before another join filled it.
class CircuitMembershipTest < ActionDispatch::IntegrationTest
  setup do
    @ada = connected_user(name: "Ada", username: "ada")
    @bex = connected_user(name: "Bex", username: "bex")
    @cy = connected_user(name: "Cy", username: "cy")
    @circuit = create_circuit(@ada, @bex, @cy)
    @week = @circuit.current_week!
  end

  test "leaving and rejoining in the same week counts the member on that week again" do
    sign_in_as @cy
    delete circuit_path
    assert_not @week.members.counted.exists?(user: @cy)

    post join_circuit_path, params: { code: @circuit.join_code }
    assert @circuit.reload.member?(@cy)
    assert @week.members.counted.exists?(user: @cy)

    get circuit_path
    File.write(Rails.root.join("tmp/screenshots/circuit_rejoined.html"), response.body)
  end

  test "deleting a circuit and forming a new one doesn't message the same invitee again" do
    host = connected_user(name: "Dee", username: "dee")
    target = connected_user(name: "Eli", username: "eli")
    sign_in_as host

    3.times do |n|
      post circuit_path, params: { circuit: { name: "Loop #{n}" } }
      post circuit_invitations_path, params: { username: "eli" }
      delete circuit_path
    end

    assert_equal 3, CircuitInvitation.where(invitee: target).count
    assert_equal 1, target.notifications.circuit.count
    File.write(Rails.root.join("tmp/screenshots/circuit_reinvite_notifications.json"),
               target.notifications.pluck(:title).to_json)
  end

  test "a week isn't closed as missed while Hackatime is down, and closes once the retry day has passed" do
    [ @ada, @bex, @cy ].each do |user|
      create_project(user: user)
      user.update!(hackatime_token_expires_at: 1.year.from_now)
    end
    week = @circuit.weeks.create!(starts_on: CircuitWeek.current_starts_on - 7, status: :open)
    [ @ada, @bex, @cy ].each { week.members.create!(user: it) }
    stub_request(:get, %r{/api/v1/users/[^/]+/stats}).to_return(status: 503)

    travel_to(week.ends_at + 1.hour) { Circuits::Settle.close!(week) }
    assert week.reload.open?
    travel_to(week.ends_at + 2.hours) { Circuits::Settle.close!(week) }
    assert week.reload.open?

    travel_to week.ends_at + Circuits::Settle::CLOSE_RETRY_FOR + 1.hour do
      Circuits::Settle.close!(week)
    end
    assert week.reload.missed?
  end

  test "a join from a stale copy of a circuit that just filled up is refused" do
    stale = Circuit.find(@circuit.id)
    stale.active_memberships.load
    2.times { @circuit.admit!(connected_user) }

    assert_raises(Circuit::Refused) { stale.admit!(connected_user) }
    assert_equal Circuit::MAX_SIZE, @circuit.reload.active_memberships.count
  end
end
