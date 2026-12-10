# frozen_string_literal: true

require "test_helper"

class UtmTrackingTest < ActionDispatch::IntegrationTest
  setup { FileUtils.mkdir_p(Rails.root.join("tmp/screenshots")) }

  test "a new member who arrived from a UTM link has the UTM values recorded" do
    get root_path(utm_source: "slack", utm_medium: "social", utm_campaign: "launch",
                  utm_term: "rails", utm_content: "banner")

    sign_in_as(User.new(hca_id: "hca-utm", email: "utm@example.com", name: "Utm"))

    user = User.find_by!(hca_id: "hca-utm")
    assert_equal %w[slack social launch rails banner],
                 [ user.utm_source, user.utm_medium, user.utm_campaign, user.utm_term, user.utm_content ]
  end

  test "the first UTM link a visitor opens is the one recorded" do
    get root_path(utm_source: "email", utm_campaign: "first")
    get root_path(utm_source: "slack", utm_campaign: "second")

    sign_in_as(User.new(hca_id: "hca-first", email: "first@example.com", name: "First"))

    user = User.find_by!(hca_id: "hca-first")
    assert_equal %w[email first], [ user.utm_source, user.utm_campaign ]
  end

  test "UTM values on a page that redirects signed-out visitors are still recorded" do
    get settings_path(utm_source: "poster")
    assert_response :redirect

    sign_in_as(User.new(hca_id: "hca-redirect", email: "redirect@example.com", name: "Redirect"))

    assert_equal "poster", User.find_by!(hca_id: "hca-redirect").utm_source
  end

  test "an existing member signing in from a UTM link is not re-attributed" do
    existing = create_user(username: "hornet")

    get root_path(utm_source: "slack")
    sign_in_as(existing)

    assert_nil existing.reload.utm_source
  end

  test "non-string and overlong UTM values are ignored or cut short" do
    get "/?utm_source[]=a&utm_medium=#{'x' * 500}"

    sign_in_as(User.new(hca_id: "hca-odd", email: "odd@example.com", name: "Odd"))

    user = User.find_by!(hca_id: "hca-odd")
    assert_nil user.utm_source
    assert_equal "x" * UtmTracking::MAX_LENGTH, user.utm_medium
  end

  test "UTM values keep only plain characters, so the session cookie stays small" do
    long = "<" * UtmTracking::MAX_LENGTH
    get "/?#{UtmTracking::PARAMS.map { |key| "#{key}=#{CGI.escape(long)}" }.join('&')}"
    assert_response :success
    assert_operator cookies.to_hash.values.sum(&:bytesize), :<, 2048

    get "/?utm_source=a%00b%3Cc&utm_medium=launch-2026_v1.2+promo"

    sign_in_as(User.new(hca_id: "hca-chars", email: "chars@example.com", name: "Chars"))

    user = User.find_by!(hca_id: "hca-chars")
    assert_equal [ "abc", "launch-2026_v1.2 promo" ], [ user.utm_source, user.utm_medium ]
  end

  test "an admin sees the UTM values on the user page" do
    user = create_user(username: "zote", utm_source: "slack", utm_medium: "social", utm_campaign: "launch")

    sign_in_as(create_user(admin: true))
    get admin_user_path(user)

    assert_select "[data-testid=utm-values]", text: "slack / social / launch"
    File.write(Rails.root.join("tmp/screenshots/utm_admin_user.html"), response.body)
  end
end
