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

  test "a one-letter last name blocks shipping, even with an override" do
    user = User.from_omniauth(auth_hash(ysws_eligible: true, given_name: "Ada", family_name: "L"))

    assert user.last_name_incomplete?
    assert_not user.can_ship?

    user.update!(ship_override: true)
    assert_not user.can_ship?

    User.from_omniauth(auth_hash(ysws_eligible: true, family_name: "Lovelace"))
    assert_not user.reload.last_name_incomplete?
    assert user.can_ship?
  end

  test "a blank last name is not treated as a one-letter one" do
    user = User.from_omniauth(auth_hash(ysws_eligible: true))

    assert_nil user.last_name
    assert_not user.last_name_incomplete?
    assert user.can_ship?
  end

  test "keys on the sub claim, so a changed email is an update not a new user" do
    first = User.from_omniauth(auth_hash(email: "old@example.com"))
    second = User.from_omniauth(auth_hash(email: "new@example.com"))

    assert_equal first.id, second.id
    assert_equal "new@example.com", second.reload.email
  end

  test "does not clobber optional claims that a later sign-in omits" do
    User.from_omniauth(auth_hash(slack_id: "U123"))
    user = User.from_omniauth(auth_hash)

    assert_equal "U123", user.slack_id
  end

  test "reads an address that arrives as JSON in a string" do
    user = User.from_omniauth(auth_hash(address: '{"country":"US"}'))

    assert_equal "US", user.country
  end

  test "an unparseable birthday leaves the column alone rather than raising" do
    user = User.from_omniauth(auth_hash(birthdate: "sometime in March"))

    assert_nil user.birthday
  end

  test "an address in a shape nothing recognises leaves the country alone" do
    User.from_omniauth(auth_hash(address: { "country" => "GB" }))
    user = User.from_omniauth(auth_hash(address: "12 Somewhere Street"))

    assert_equal "GB", user.country
  end

  test "raises when the provider sends no uid" do
    assert_raises(ArgumentError) { User.from_omniauth(auth_hash(uid: nil)) }
  end

  test "promotes a bootstrap admin on first sign-in only" do
    with_bootstrap_admins("maker@example.com") do
      user = User.from_omniauth(auth_hash)
      assert user.admin?, "should be promoted on creation"
    end

    user = User.find_by(hca_id: "ident!abc")
    user.update!(role: :participant)

    with_bootstrap_admins("maker@example.com") do
      assert_not User.from_omniauth(auth_hash).admin?
    end
  end

  test "bootstrap matching ignores case and surrounding whitespace" do
    with_bootstrap_admins(" MAKER@example.com , other@example.com ") do
      assert User.from_omniauth(auth_hash).admin?
    end
  end

  test "promotes a bootstrap admin by hca_id when no email arrives" do
    with_env("BOOTSTRAP_ADMIN_HCA_IDS", "ident!abc") do
      user = User.from_omniauth(auth_hash(email: nil))

      assert user.super_admin?
      assert_nil user.email
    end
  end

  test "hca_id bootstrap matching ignores case and surrounding whitespace" do
    with_env("BOOTSTRAP_ADMIN_HCA_IDS", " IDENT!ABC , ident!other ") do
      assert User.from_omniauth(auth_hash(email: nil)).super_admin?
    end
  end

  test "an account not on either list is nobody special" do
    with_env("BOOTSTRAP_ADMIN_HCA_IDS", "ident!somebody-else") do
      with_bootstrap_admins("somebody-else@example.com") do
        assert User.from_omniauth(auth_hash).role_participant?
      end
    end
  end

  # Guards against the front gate's typed email (sent as unverified `login_hint`) ever
  # reaching the bootstrap list — only the provider's own claim counts, or anyone could type their way to admin.
  test "only the provider's own email can put an account on the bootstrap list" do
    with_bootstrap_admins("annabel@hackclub.com") do
      impostor = User.from_omniauth(auth_hash(uid: "ident!impostor", email: "stranger@example.com"))

      assert impostor.role_participant?
      assert_not impostor.admin?
    end
  end

  test "an expired token counts as disconnected" do
    user = create_user(hackatime_access_token: "tok", hackatime_token_expires_at: 1.minute.ago)

    assert user.hackatime_token_expired?
    assert_not user.hackatime_connected?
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

  test "a guild is never re-rolled" do
    user = create_user
    dealt = user.guild

    user.update!(username: "bramric")
    user.save!

    assert_equal dealt, user.reload.guild
  end

  private

  def with_bootstrap_admins(value, &block) = with_env("BOOTSTRAP_ADMIN_EMAILS", value, &block)

  def with_env(name, value)
    previous = ENV[name]
    ENV[name] = value
    yield
  ensure
    ENV[name] = previous
  end
end
