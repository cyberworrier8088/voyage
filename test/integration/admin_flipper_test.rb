# frozen_string_literal: true

require "test_helper"

class AdminFlipperTest < ActionDispatch::IntegrationTest
  test "only a signed-in super admin reaches the Flipper UI" do
    get "/admin/flipper/features"
    assert_response :not_found

    member = create_user
    sign_in_as member
    get "/admin/flipper/features"
    assert_response :not_found

    sign_in_as create_user(admin: true)
    get "/admin/flipper/features"
    assert_response :not_found

    sign_in_as create_user(role: :super_admin)
    get "/admin/flipper/features"
    assert_response :ok
    File.write(Rails.root.join("tmp/admin-flipper-features.html"), response.body)

    post admin_user_impersonation_path(member)
    get "/admin/flipper/features"
    assert_response :not_found
  end

  test "a suspended super admin with a live session doesn't reach the Flipper UI" do
    admin = sign_in_as(create_user(role: :super_admin))
    admin.update!(suspended_at: Time.current)

    get "/admin/flipper/features"

    assert_response :not_found
  end
end
