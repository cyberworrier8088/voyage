# frozen_string_literal: true

require "test_helper"

class NoticeSendersTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    Rails.application.config.slack.token = "xoxb-test"
    @member = create_veteran(name: "Quirrel", slack_id: "U1")
    @item = ShopItem.create!(name: "Lumafly lantern", status: :hidden)
  end

  teardown do
    Rails.application.config.slack.token = nil
    Rails.application.config.slack.npc_senders = false
  end

  test "shop DMs come from Annie, review DMs from Cecil, and staff matters from the app itself" do
    Rails.application.config.slack.npc_senders = true
    project = create_shipped_project(user: @member, title: "Tide Clock")

    posts = posted do
      Notices.order_placed(place_order)
      Notices.verdict(project, verdict: :approved, reason: "Lovely README.", coins: 80)
      Notices.reverted(project, reason: "Idle editor time.", coins: 80)
    end

    annie, cecil, plain = posts
    assert_equal "Annie", annie["username"]
    assert_match %r{\Ahttps?://.+/portraits/annie\.png\z}, annie["icon_url"]
    assert_equal "Cecil", cecil["username"]
    assert_match %r{/portraits/cecil\.png\z}, cecil["icon_url"]
    assert_nil plain["username"]
    assert_nil plain["icon_url"]
    assert_equal %w[D1 D1 U1], posts.pluck("channel")

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/notice_senders.json"), JSON.pretty_generate(posts))
  end

  test "Cecil passes on staff messages, but an account suspension comes from the app itself" do
    Rails.application.config.slack.npc_senders = true
    staff = create_veteran(name: "Hornet", slack_id: "U2")

    posts = posted do
      Notices.staff_message(@member, text: "Your sticker order shipped.", from: staff)
      Notices.account_suspended(@member)
    end

    cecil, plain = posts
    assert_equal "Cecil", cecil["username"]
    assert_includes cecil["text"], "Your sticker order shipped."
    assert_nil plain["username"]
  end

  test "a bot without im:write still sends Annie's DM, to the member's user ID" do
    Rails.application.config.slack.npc_senders = true

    posts = posted(open_dm: { ok: false, error: "missing_scope" }) { Notices.order_placed(place_order) }

    assert_equal "Annie", posts.sole["username"]
    assert_equal "U1", posts.sole["channel"]
  end

  test "without the setting every DM comes from the app, since Slack needs an extra scope for custom senders" do
    posts = posted { Notices.order_placed(place_order) }

    assert_nil posts.sole["username"]
  end

  private

  def place_order
    ShopOrder.create!(user: @member, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                      region: "usa", unit_coins: 10, total_coins: 10, unit_gems: 0, total_gems: 0)
  end

  def posted(open_dm: { ok: true, channel: { id: "D1" } }, &)
    bodies = []
    stub_request(:post, slack_url("chat.postMessage")).with(query: hash_including({})).to_return do |request|
      bodies << JSON.parse(request.body)
      { status: 200, body: { ok: true, ts: "1" }.to_json, headers: { "Content-Type" => "application/json" } }
    end
    stub_request(:post, slack_url("conversations.open")).with(query: hash_including({})).to_return(
      status: 200, body: open_dm.to_json, headers: { "Content-Type" => "application/json" }
    )
    stub_request(:get, /users\.lookupByEmail|users\.info/).to_return(
      status: 200, body: { ok: true, user: { id: "U1" } }.to_json, headers: { "Content-Type" => "application/json" }
    )
    perform_enqueued_jobs(only: SlackDmJob, &)
    bodies
  end
end
