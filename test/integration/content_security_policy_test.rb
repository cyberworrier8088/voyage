# frozen_string_literal: true

require "test_helper"

# The policy is only worth having if it is enforced and if the app's own inline
# scripts still run under it.
class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  def policy = response.headers["Content-Security-Policy"]

  test "the policy is enforced rather than reported" do
    get root_path

    assert policy.present?
    assert_nil response.headers["Content-Security-Policy-Report-Only"]
  end

  # `style-src-attr` is the one exception, and it is there because a nonce
  # cannot be attached to an attribute. Script is where it would matter.
  test "no script is allowed by blanket permission" do
    get root_path

    assert_not_includes policy[/script-src [^;]*/], "unsafe-inline"
    assert_not_includes policy, "unsafe-eval"
    assert_equal 1, policy.scan("unsafe-inline").size
    assert_includes policy, "style-src-attr 'unsafe-inline'"
    assert_includes policy, "object-src 'none'"
    assert_includes policy, "base-uri 'self'"
    # 'self' rather than 'none' because the mobile suite frames the app in
    # itself; cross-origin framing is still refused.
    assert_includes policy, "frame-ancestors 'self'"
  end

  # The importmap and the module script that boots the app are inline, so if
  # they are not nonced the app has no JavaScript at all.
  test "the importmap carries the nonce the header names" do
    get root_path

    nonce = policy[/script-src [^;]*'nonce-([^']+)'/, 1]

    assert nonce.present?, "script-src names no nonce: #{policy}"
    assert_select %(script[type="importmap"][nonce="#{nonce}"]), count: 1
  end

  # A visitor with no session is the case a session-id nonce gets wrong.
  test "a signed-in page is nonced too" do
    sign_in_as create_user

    get overview_path
    nonce = policy[/script-src [^;]*'nonce-([^']+)'/, 1]

    assert nonce.present?
    assert_select %(script[type="importmap"][nonce="#{nonce}"]), count: 1
  end
end
