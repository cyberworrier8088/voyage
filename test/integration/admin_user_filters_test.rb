# frozen_string_literal: true

require "test_helper"

class AdminUserFiltersTest < ActionDispatch::IntegrationTest
  test "an admin narrows the user list to suspended, Hackatime-banned, unverified or staff accounts" do
    admin = create_user(admin: true, name: "Elderbug")
    suspended = create_user(name: "Zote", suspended_at: Time.current)
    banned = create_user(name: "Bretta", hackatime_trust_level: User::HACKATIME_BANNED_LEVEL)
    unverified = create_user(name: "Sly", ysws_eligible: false, verification_status: "needs_submission")
    fulfiller = create_user(name: "Iselda", role: :fulfiller)
    sign_in_as admin

    {
      "suspended" => [ suspended ],
      "hackatime_banned" => [ banned ],
      "unverified" => [ unverified ],
      "staff" => [ admin, fulfiller ]
    }.each do |filter, expected|
      get admin_users_path(filter: filter)
      assert_response :success
      shown = User.where(id: css_select("a[href^='/admin/users/']").filter_map { it["href"][%r{\A/admin/users/(\d+)\z}, 1] })
      assert_equal expected.map(&:id).sort, shown.ids.sort, "filter #{filter}"
    end

    get admin_users_path(filter: "hackatime_banned")
    assert_select ".chip", text: "Hackatime banned"
    File.write(Rails.root.join("tmp/screenshots/admin_user_filters.html"), response.body)
  end
end
