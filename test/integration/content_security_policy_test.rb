# frozen_string_literal: true

require "test_helper"

class ContentSecurityPolicyTest < ActionDispatch::IntegrationTest
  def policy = response.headers["Content-Security-Policy"]

  test "the policy is enforced rather than reported" do
    get root_path

    assert policy.present?
    assert_nil response.headers["Content-Security-Policy-Report-Only"]
  end

  test "no script is allowed by blanket permission" do
    get root_path

    assert_not_includes policy[/script-src [^;]*/], "unsafe-inline"
    assert_not_includes policy, "unsafe-eval"
    assert_equal 1, policy.scan("unsafe-inline").size
    assert_includes policy, "style-src-attr 'unsafe-inline'"
    assert_includes policy, "object-src 'none'"
    assert_includes policy, "base-uri 'self'"
    assert_includes policy, "frame-ancestors 'self'"
  end

  test "the importmap carries the nonce the header names" do
    get root_path

    nonce = policy[/script-src [^;]*'nonce-([^']+)'/, 1]

    assert nonce.present?, "script-src names no nonce: #{policy}"
    assert_select %(script[type="importmap"][nonce="#{nonce}"]), count: 1
  end

  test "a signed-in page is nonced too" do
    sign_in_as create_user

    get overview_path
    nonce = policy[/script-src [^;]*'nonce-([^']+)'/, 1]

    assert nonce.present?
    assert_select %(script[type="importmap"][nonce="#{nonce}"]), count: 1
  end
end
