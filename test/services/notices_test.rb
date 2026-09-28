# frozen_string_literal: true

require "test_helper"

class NoticesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| with_parts(ActiveJob::Arguments.deserialize(job["arguments"]).first) }
  end

  def with_parts(args)
    blocks = args[:blocks]
    button = blocks.select { |b| b["type"] == "actions" }.flat_map { |b| b["elements"] }.find { |e| e["url"] }
    fields = blocks.flat_map { |b| Array(b["fields"]) }.to_h { |f| f["text"].split("\n", 2) }
    args.merge(path: button["url"].delete_prefix(Rails.application.config.app_url),
               title: blocks.find { |b| b["type"] == "header" }&.dig("text", "text"), fields: fields)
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
    assert_equal "🛒 Order ##{order.id} placed", sent[:title]
    assert_includes sent[:text], "Your order for *2 × Trail cap (Large, Moss)* was successfully placed!"
    assert_includes sent[:text], "<#{Rails.application.config.app_url}#{sent[:path]}|your inventory>"
    assert_not_includes sent[:text], "ships once"
    assert_equal({ "*Total*" => "120 coins", "*Shop region*" => "USA" }, sent[:fields])
    assert_includes sent[:text], "*Your note on the order*\n>Leave it at the front desk."
  end

  test "a buyer's note can't inject Slack links or mentions" do
    order = create_order(user_note: "<!channel> see <https://x.example|here> & thanks")
    sent = messages_from { Notices.order_placed(order) }.sole

    assert_includes sent[:text], "&lt;!channel&gt; see &lt;https://x.example|here&gt; &amp; thanks"
  end

  test "a fulfilled order carries the fulfiller's note in full" do
    order = create_order(status: :fulfilled, fulfilled_at: Time.current,
                         external_note: "Shipped via USPS.\nTracking: 9400 1234 5678")
    sent = messages_from { Notices.order_fulfilled(order) }.sole

    assert_equal "📦 Order ##{order.id} is on its way", sent[:title]
    assert_includes sent[:text], "*2 × Trail cap (Large, Moss)* has been fulfilled"
    assert_includes sent[:text], "*The fulfiller wrote*\n>Shipped via USPS.\n>Tracking: 9400 1234 5678"
  end

  test "a fulfilled order without a note is just the good news" do
    order = create_order(status: :fulfilled, fulfilled_at: Time.current)
    sent = messages_from { Notices.order_fulfilled(order) }.sole

    assert_not_includes sent[:text], "wrote"
  end
end
