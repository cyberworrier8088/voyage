# frozen_string_literal: true

require "test_helper"

class DialogErrorsTest < ActionDispatch::IntegrationTest
  SHIP_TAGS = { project_type: "software", platforms: %w[web] }.freeze
  TURBO = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze

  test "a failed ship over Turbo puts the error in the dialog and reloads the checks" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    sign_in_as(project.user)

    post ship_project_path(project), params: { project: SHIP_TAGS.merge(reship_summary: " ") }, headers: TURBO

    assert_response :unprocessable_content
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_select "turbo-stream[action=update][target=ship-error] p[role=alert]",
                  text: /what's new since your last ship/i
    assert_select "turbo-stream[action=replace][target=project_checks] turbo-frame#project_checks"
    assert project.reload.rejected?
  end

  test "a failed ship without Turbo still redirects with a flash" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    sign_in_as(project.user)

    post ship_project_path(project), params: { project: SHIP_TAGS.merge(reship_summary: " ") }

    assert_redirected_to project_path(project)
    assert_match(/what's new since your last ship/i, flash[:alert])
  end

  test "a failed order over Turbo puts the error in the checkout dialog" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    sign_in_as(create_veteran)

    post shop_orders_path, params: { item_id: item.id, region: "usa", quantity: 0 }, headers: TURBO

    assert_response :unprocessable_content
    assert_select "turbo-stream[action=update][target=shop-order-error] p[role=alert]", text: /at least one/i
    assert_equal 0, ShopOrder.count
  end

  test "a failed order without Turbo still redirects with a flash" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    sign_in_as(create_veteran)

    post shop_orders_path, params: { item_id: item.id, region: "usa", quantity: 0 }

    assert_redirected_to shop_item_path(item, region: "usa")
    assert_match(/at least one/i, flash[:alert])
  end
end
