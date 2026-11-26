# frozen_string_literal: true

require "test_helper"

class AppPolishTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SAVED = Rails.root.join("tmp/screenshots/app-polish")

  def save(name)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join("#{name}.html"), response.body)
  end

  test "disconnecting an account or deleting an invitation asks first" do
    owner = connected_user(lapse_user_id: "lp_1", lapse_access_token: "lp_token", slack_user_token: "xoxp-photo")
    invitee = create_user(name: "Tiso")
    invitation = create_circuit(owner).invitations.create!(inviter: owner, invitee: invitee, expires_at: 3.days.from_now)
    sign_in_as owner

    get settings_path(tab: "profile")
    save "settings-profile"
    assert_select "form[action=?][data-turbo-confirm*=?]", hackatime_connection_path, "Disconnect Hackatime?"
    assert_select "form[action=?][data-turbo-confirm*=?]", lapse_connection_path, "Disconnect Lapse?"
    assert_select "form#slack-disconnect[data-turbo-confirm*=?]", "Disconnect Slack?"

    get circuit_path
    follow_redirect!
    save "circuit"
    assert_select "form[action=?][data-turbo-confirm=?]", circuit_invitation_path(invitation),
                  "Delete the invitation to Tiso? They won't be able to accept it."
  end

  test "the empty coins page links to projects" do
    sign_in_as create_user

    get coins_path
    save "coins-empty"
    assert_select "h2", text: "No coins yet"
    assert_select "a[href=?]", projects_path, text: "Projects"
  end

  test "project messages name the project and its place in the queue" do
    owner = create_user
    waiting = create_shipped_project(title: "Earlier Thing")
    project = create_project(user: owner, title: "Tide <Clock>")
    sign_in_as owner

    project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    post project_devlogs_path(project),
         params: { devlog: { body: "Wired the display up to the tide table and fixed an off-by-one in the refresh timer." } }
    assert_equal "Devlog posted on Tide <Clock>.", flash[:notice]

    post ship_project_path(project)
    assert project.reload.submitted?
    assert waiting.submitted?
    assert_equal "Shipped! Tide <Clock> is 2nd in the review queue.", flash[:notice]
    follow_redirect!
    save "shipped"
    assert_includes response.body, "Tide &lt;Clock&gt; is 2nd in the review queue."
    assert_not_includes response.body, "Tide <Clock> is 2nd"

    draft = create_project(user: owner, title: "Spare Draft")
    patch project_path(draft), params: { project: { description: "#{draft.description} More detail." } }
    assert_equal "Spare Draft was updated.", flash[:notice]

    delete project_path(draft)
    assert_equal "Spare Draft was deleted.", flash[:notice]
  end

  test "checkout opens the order, and a short balance is stated in words" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    gemmed = ShopItem.create!(name: "Crystal Lamp", tier: :micro, kind: :fun, stock: 5, gem_cost: 3)
    gemmed.shop_item_regions.create!(region: :usa, hours: 1)
    costly = ShopItem.create!(name: "Great Lantern", tier: :micro, kind: :fun, stock: 5)
    costly.shop_item_regions.create!(region: :usa, hours: 500)
    buyer = sign_in_as create_veteran(address_line_1: "1 Crossroads Way", country: "US", verification_status: "verified")

    get shop_path(region: "usa")
    save "shop"
    missing = costly.price_in("usa") - buyer.spendable_coins
    assert_select "a[href*=?] .shop-price", shop_item_path(costly), text: /#{missing} short/

    get shop_item_path(gemmed, region: "usa")
    save "item-gems-short"
    assert_includes response.body, "You need 3 more gems."

    post shop_orders_path, params: { item_id: item.id, region: "usa", quantity: 1 }
    order = buyer.shop_orders.last
    assert_redirected_to inventory_path(page: 1, show: "shop_order_#{order.id}")
    assert_equal "Order ##{order.id} placed. Pocket Lantern ships once it's fulfilled.", flash[:notice]
    follow_redirect!
    save "order-placed"
    assert_includes response.body, "Order ##{order.id} placed. Pocket Lantern ships once it&#39;s fulfilled."
  end

  test "a rejection can't go out as an unedited template, and the form keeps unsent text" do
    project = create_shipped_project(title: "Tide Clock")
    sign_in_as create_reviewer
    template = ReviewDecision::REJECTION_TEMPLATES.fetch("no_readme")[:text]

    get review_project_path(project)
    assert_select "form#review_decision_form[data-controller~=draft-keeper][data-draft-keeper-key-value=?]",
                  "voyage:review:#{project.id}:#{project.ship_history.size}"
    assert_select "textarea[name=?][data-draft-keeper-target=field]", "review_decision[message]"

    post review_project_decision_path(project), params: { review_decision: { verdict: "reject", message: " #{template} " } }
    assert_response :unprocessable_content
    save "template-refused"
    assert project.reload.submitted?
    assert_includes response.body, "Add what this member needs to change before you send this rejection."
    assert_select ".toast--alert[data-toast-delay-value='0']"

    post review_project_decision_path(project),
         params: { review_decision: { verdict: "reject", message: "#{template} The repo has only a LICENSE file." } }
    assert project.reload.rejected?
  end
end
