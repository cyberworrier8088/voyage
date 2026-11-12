# frozen_string_literal: true

require "test_helper"

class CoinHistoryTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user(name: "Hornet")
    sign_in_as @member
  end

  test "a member sees every change to their balance with what caused it" do
    project = create_project(user: @member, title: "Silk Loom")
    LedgerEntry.grant!(user: @member, kind: :granted, coins: 20, reason: "Helped at the workshop.")
    LedgerEntry.grant!(user: @member, kind: :approved, coins: 40, source: project)
    LedgerEntry.grant!(user: @member, kind: :approval_reversed, coins: -40, source: project,
                       reason: "The demo was someone else's.")

    get coins_path
    assert_response :success
    assert_select "li", text: /Coins granted.*Helped at the workshop\.|Helped at the workshop\..*Coins granted/m
    assert_select "li", text: /Approval reversed/ do
      assert_select "a[href=?]", project_path(project), text: "Silk Loom"
      assert_select "*", text: /−40|-40/
      assert_select "*", text: /someone else's/
    end
    assert_select "*", text: /#{@member.spendable_coins} spendable/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/coin_history.html"), response.body)
  end

  test "nobody else's entries show" do
    LedgerEntry.grant!(user: create_user, kind: :granted, coins: 99, reason: "Not yours.")
    get coins_path
    assert_select "li", text: /Not yours/, count: 0
  end

  test "the inventory page and a coin grant's notification both lead to the history" do
    get inventory_path
    assert_select "a[href=?]", coins_path

    LedgerEntry.grant!(user: @member, kind: :granted, coins: 5, reason: "Bug report.")
    assert_equal coins_path, @member.notifications.sole.path
  end
end
