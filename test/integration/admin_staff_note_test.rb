# frozen_string_literal: true

require "test_helper"

class AdminStaffNoteTest < ActionDispatch::IntegrationTest
  test "an admin leaves a staff note on a user that fulfillers see and the member never does" do
    admin = create_user(admin: true, name: "Elderbug")
    member = create_user(name: "Zote")
    sign_in_as admin

    patch staff_note_admin_user_path(member), params: { staff_note: "  Two accounts, same address. Watch orders.  " }
    assert_redirected_to admin_user_path(member)
    assert_equal "Two accounts, same address. Watch orders.", member.reload.staff_note
    logged = AdminAction.find_by!(target: member, action: "user.note_changed")
    assert_equal [ nil, "Two accounts, same address. Watch orders." ], logged.details["staff_note"]

    get admin_user_path(member)
    assert_select "textarea[name=staff_note]", text: /Two accounts/
    File.write(Rails.root.join("tmp/screenshots/admin_staff_note.html"), response.body)

    fulfiller = create_user(name: "Iselda", role: :fulfiller)
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    order = ShopOrder.create!(user: member, shop_item: item, item_name: "Pocket Lantern", quantity: 1,
                              status: :placed, region: "usa", unit_coins: 0, total_coins: 0,
                              unit_gems: 0, total_gems: 0)
    sign_in_as fulfiller
    get fulfilment_order_path(order)
    assert_select ".buyer-panel", text: /Two accounts, same address/

    sign_in_as member
    get root_path
    assert_not_includes response.body, "Two accounts"

    sign_in_as fulfiller
    patch staff_note_admin_user_path(member), params: { staff_note: "overwritten" }
    assert_response :not_found
    assert_equal "Two accounts, same address. Watch orders.", member.reload.staff_note
  end
end
