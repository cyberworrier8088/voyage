# frozen_string_literal: true

require "test_helper"

class UserTest < ActiveSupport::TestCase
  def auth_hash(uid: "ident!abc", **overrides)
    raw = { "email" => "maker@example.com", "name" => "A Maker" }.merge(overrides.stringify_keys)
    OmniAuth::AuthHash.new(
      provider: "hack_club", uid: uid,
      info: { email: raw["email"], name: raw["name"] },
      extra: { raw_info: raw }
    )
  end

  test "creates a user from the omniauth payload" do
    user = User.from_omniauth(auth_hash(slack_id: "U123", verification_status: "verified", ysws_eligible: true))

    assert_equal "ident!abc", user.hca_id
    assert_equal "maker@example.com", user.email
    assert_equal "A Maker", user.name
    assert_equal "U123", user.slack_id
    assert_equal "verified", user.verification_status
    assert user.ysws_eligible?
    assert_not user.admin?
  end

  test "re-finds the same user on a second sign-in rather than duplicating" do
    first = User.from_omniauth(auth_hash)

    assert_no_difference "User.count" do
      second = User.from_omniauth(auth_hash(name: "Renamed"))
      assert_equal first.id, second.id
      assert_equal "Renamed", second.name
    end
  end

  test "keys on the sub claim, so a changed email is an update not a new user" do
    first = User.from_omniauth(auth_hash(email: "old@example.com"))
    second = User.from_omniauth(auth_hash(email: "new@example.com"))

    assert_equal first.id, second.id
    assert_equal "new@example.com", second.reload.email
  end

  test "does not clobber optional claims that a later sign-in omits" do
    User.from_omniauth(auth_hash(slack_id: "U123"))
    # Scope refused on the second round trip: no slack_id key at all.
    user = User.from_omniauth(auth_hash)

    assert_equal "U123", user.slack_id
  end

  test "raises when the provider sends no uid" do
    assert_raises(ArgumentError) { User.from_omniauth(auth_hash(uid: nil)) }
  end

  test "promotes a bootstrap admin on first sign-in only" do
    with_bootstrap_admins("maker@example.com") do
      user = User.from_omniauth(auth_hash)
      assert user.admin?, "should be promoted on creation"
    end

    # Demoted later, then signs in again: stays demoted.
    user = User.find_by(hca_id: "ident!abc")
    user.update!(admin: false)

    with_bootstrap_admins("maker@example.com") do
      assert_not User.from_omniauth(auth_hash).admin?
    end
  end

  test "bootstrap matching ignores case and surrounding whitespace" do
    with_bootstrap_admins(" MAKER@example.com , other@example.com ") do
      assert User.from_omniauth(auth_hash).admin?
    end
  end

  # --- Hackatime state ---------------------------------------------------

  test "an expired token counts as disconnected" do
    user = create_user(hackatime_access_token: "tok", hackatime_token_expires_at: 1.minute.ago)

    assert user.hackatime_token_expired?
    assert_not user.hackatime_connected?
  end

  test "a live token counts as connected" do
    assert connected_user.hackatime_connected?
  end

  test "a token with no expiry counts as connected" do
    assert create_user(hackatime_access_token: "tok").hackatime_connected?
  end

  test "the access token is encrypted at rest" do
    user = create_user(hackatime_access_token: "super-secret")
    raw = User.connection.select_value("SELECT hackatime_access_token FROM users WHERE id = #{user.id}")

    assert_not_equal "super-secret", raw
    assert_equal "super-secret", user.reload.hackatime_access_token
  end

  # --- Counting window ---------------------------------------------------

  test "falls back to the program default start date" do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    user = create_user

    assert_equal Date.new(2026, 6, 1), user.counting_start_on
    assert user.inherits_start_date?
  end

  test "a per-user override beats the program default" do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    user = create_user(hackatime_start_on: Date.new(2026, 7, 15))

    assert_equal Date.new(2026, 7, 15), user.counting_start_on
    assert_not user.inherits_start_date?
  end

  private

  def with_bootstrap_admins(value)
    previous = ENV["BOOTSTRAP_ADMIN_EMAILS"]
    ENV["BOOTSTRAP_ADMIN_EMAILS"] = value
    yield
  ensure
    ENV["BOOTSTRAP_ADMIN_EMAILS"] = previous
  end
end
