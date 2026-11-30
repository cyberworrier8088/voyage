# frozen_string_literal: true

require "test_helper"

class ConnectionReturnTest < ActionDispatch::IntegrationTest
  # The provider callback redirects to the configured app host, so the session cookie has to be on that host.
  setup do
    host! URI(Rails.application.config.app_url).authority
    ActionController::Base.allow_forgery_protection = true
  end
  teardown { ActionController::Base.allow_forgery_protection = false }

  test "connecting Hackatime from a button returns to the page it started from" do
    user = sign_in_as create_user
    get overview_path
    assert_select "form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"

    connect("hackatime", hackatime_auth_hash(uid: "77", token: "ht_live"), back: true, from: settings_url(tab: "profile"))

    assert_redirected_to settings_url(tab: "profile")
    assert_equal "Hackatime connected.", flash[:notice]
    assert user.reload.hackatime_connected?
    follow_redirect!
    save_body "hackatime-returned"
  end

  test "connecting Lapse from a button returns to the page it started from" do
    user = sign_in_as create_user

    connect("lapse", lapse_auth_hash(uid: "lp_77", token: "lp_live", handle: "mapmaker"), back: true,
            from: settings_url(tab: "profile"))

    assert_redirected_to settings_url(tab: "profile")
    assert_equal "Lapse connected.", flash[:notice]
    assert user.reload.lapse_connected?
  end

  test "a Hackatime account linked elsewhere returns with the reason" do
    connected_user(hackatime_user_id: "77")
    sign_in_as create_user

    connect("hackatime", hackatime_auth_hash(uid: "77"), back: true, from: overview_url)

    assert_redirected_to overview_url
    assert_match(/already linked/, flash[:alert])
  end

  test "cancelling at Hackatime returns to the starting page with a message" do
    user = sign_in_as create_user

    connect("hackatime", :access_denied, back: true, from: settings_url(tab: "profile"))

    assert_redirected_to settings_url(tab: "profile")
    assert_equal "Hackatime wasn't connected. Try again.", flash[:alert]
    assert_not user.reload.hackatime_connected?
  end

  test "a connection opened in a new tab still ends on the page that says to close it" do
    sign_in_as create_user

    connect("hackatime", hackatime_auth_hash(uid: "77"), back: false, from: new_project_url)

    assert_response :success
    assert_select "h2", text: "Hackatime connected"
  end

  test "a page outside Voyage is never followed, and the member ends on the overview" do
    sign_in_as create_user

    connect("hackatime", hackatime_auth_hash(uid: "77"), back: true, from: "https://example.com/phish")

    assert_redirected_to overview_path
    assert_equal "Hackatime connected.", flash[:notice]
  end

  private

  def connect(provider, auth, back:, from:)
    OmniAuth.config.mock_auth[provider.to_sym] = auth
    get overview_path
    token = css_select("meta[name=csrf-token]").first["content"]
    post "/auth/#{provider}#{'?back=1' if back}", params: { authenticity_token: token }, headers: { "Referer" => from }
    follow_redirect!
  end

  def save_body(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots/connection-return"))
    File.write(Rails.root.join("tmp/screenshots/connection-return/#{name}.html"), response.body)
  end
end
