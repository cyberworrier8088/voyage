# frozen_string_literal: true

require "test_helper"

class NoticesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
  end

  test "welcome points at the overview and says what to do first" do
    user = create_user
    sent = messages_from { Notices.welcome(user) }.sole

    assert_equal "welcome", sent[:category]
    assert_equal "/home", sent[:path]
    assert_includes sent[:text], user.display_name
  end

  test "a verdict carries the reviewer's words in full" do
    project = create_shipped_project
    reason = "The screenshot is of the editor rather than the thing running.\nSend the running thing."

    sent = messages_from do
      project.reject!(reviewer: create_reviewer, reason: reason)
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], "was rejected"
    assert_includes sent[:text], "Send the running thing."
    entry = project.events.shared.where(kind: :rejected).last
    assert_equal "/projects/#{project.id}##{entry.anchor}", sent[:path]
  end

  test "every line of a quoted reason stays quoted" do
    project = create_shipped_project

    sent = messages_from do
      project.reject!(reviewer: create_reviewer, reason: "One.\nTwo.")
    end.find { |m| m[:category] == "verdict" }

    assert_includes sent[:text], ">One.\n>Two."
  end

  test "standing changes ride along with the verdict rather than arriving separately" do
    project = create_shipped_project

    sent = messages_from do
      project.approve!(reviewer: create_reviewer, message: "Good.", justification: "It works.")
    end

    assert_equal [ "verdict" ], sent.map { |m| m[:category] }
    assert_match(/New badge/, sent.sole[:text])
  end

  test "shipping sends its own standing message because nothing else carries one" do
    project = create_project

    sent = messages_from { project.ship!(actor: project.user) }

    assert_equal [ "standing" ], sent.map { |m| m[:category] }
    assert_equal "/inventory", sent.sole[:path]
  end

  test "a grant says the amount and the reason it was given" do
    user = create_user

    sent = messages_from do
      LedgerEntry.grant!(user: user, kind: :granted, coins: 50, reason: "Ran the workshop.",
                   actor: create_user(admin: true))
    end.find { |m| m[:category] == "grant" }

    assert_includes sent[:text], "50 coins"
    assert_includes sent[:text], "Ran the workshop."
  end

  test "the two streak messages say what the run was and what is not lost" do
    user = create_user(streak_days: 4)

    at_risk = messages_from { Notices.streak_at_risk(user) }.sole
    ended = messages_from { Notices.streak_ended(user, was: 4) }.sole

    assert_includes at_risk[:text], "4 days"
    assert_includes ended[:text], "keep everything you earned"
    assert_equal [ "streak", "streak" ], [ at_risk[:category], ended[:category] ]
  end

  test "a muted participant is sent nothing at all" do
    user = create_user
    user.keep_notices!([])

    assert_empty messages_from { Notices.welcome(user) }
  end

  def create_order(**attrs)
    user = create_user
    item = ShopItem.create!(name: "Trail cap", status: :hidden)
    ShopOrder.create!({ user: user, shop_item: item, item_name: item.name, quantity: 2, status: :placed,
                        region: "usa", unit_coins: 60, total_coins: 120, unit_gems: 0, total_gems: 0,
                        option_values: [ "Large", "Moss" ] }.merge(attrs))
  end

  test "a placed order says what, where, for how much, and carries the buyer's note" do
    order = create_order(user_note: "Leave it at the front desk.")
    sent = messages_from { Notices.order_placed(order) }.sole

    assert_equal "shop", sent[:category]
    assert_equal "/shop/orders/#{order.id}", sent[:path]
    assert_includes sent[:text], "2 × Trail cap (Large, Moss) for 120 coins"
    assert_includes sent[:text], "shipping to USA"
    assert_includes sent[:text], "Your note on the order:\n>Leave it at the front desk."
  end

  test "a fulfilled order carries the fulfiller's note in full" do
    order = create_order(status: :fulfilled, fulfilled_at: Time.current,
                         external_note: "Shipped via USPS.\nTracking: 9400 1234 5678")
    sent = messages_from { Notices.order_fulfilled(order) }.sole

    assert_includes sent[:text], "Order ##{order.id} is fulfilled: 2 × Trail cap (Large, Moss) is on its way."
    assert_includes sent[:text], "The fulfiller wrote:\n>Shipped via USPS.\n>Tracking: 9400 1234 5678"
  end

  test "a fulfilled order without a note is just the good news" do
    order = create_order(status: :fulfilled, fulfilled_at: Time.current)
    sent = messages_from { Notices.order_fulfilled(order) }.sole

    assert_not_includes sent[:text], "wrote"
  end

  test "a refunded order names what will not ship and what came back" do
    order = create_order(status: :refunded, refunded_at: Time.current)
    sent = messages_from { Notices.order_refunded(order) }.sole

    assert_includes sent[:text], "2 × Trail cap (Large, Moss) will not ship"
    assert_includes sent[:text], "120 coins is back in your purse"
  end
end
