# frozen_string_literal: true

require "application_system_test_case"

class CoinHistorySystemTest < ApplicationSystemTestCase
  test "a member opens their coin history from the inventory" do
    member = create_user(name: "Hornet")
    project = create_project(user: member, title: "Silk Loom")
    LedgerEntry.grant!(user: member, kind: :onboarding_completed)
    LedgerEntry.grant!(user: member, kind: :approved, coins: 40, source: project)
    LedgerEntry.grant!(user: member, kind: :approval_reversed, coins: -40, source: project,
                       reason: "The demo was someone else's.")
    LedgerEntry.grant!(user: member, kind: :granted, coins: 20, reason: "Helped at the workshop.")
    sign_in_as member

    visit inventory_path
    click_on "Coin history"

    assert_text "Approval reversed"
    assert_text "The demo was someone else's."
    screenshot "coin_history"
  end
end
