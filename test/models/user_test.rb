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

  # Only arrive on a registration granting `birthdate`/`address`; used for
  # the Airtable export's prize shipping, never rendered outside admin.

  test "reads the birthday and country claims when they arrive" do
    user = User.from_omniauth(auth_hash(birthdate: "2009-03-04",
                                        address: { "country" => "GB", "locality" => "Leeds" }))

    assert_equal Date.new(2009, 3, 4), user.birthday
    assert_equal "GB", user.country
  end

  test "keeps every part of the address, not only the country" do
    user = User.from_omniauth(auth_hash(
      given_name: "Hollow", family_name: "Knight",
      address: { "street_address" => "1 Dirtmouth Way\nAbove the well",
                 "locality" => "Dirtmouth", "region" => "Hallownest",
                 "postal_code" => "9000", "country" => "AU" }
    ))

    assert_equal "Hollow", user.first_name
    assert_equal "Knight", user.last_name
    assert_equal "1 Dirtmouth Way", user.address_line_1
    assert_equal "Above the well", user.address_line_2
    assert_equal "Dirtmouth", user.city
    assert_equal "Hallownest", user.state
    assert_equal "9000", user.postal_code
    assert_equal "AU", user.country
  end

  test "reads an address that arrives as JSON in a string" do
    user = User.from_omniauth(auth_hash(address: '{"country":"US"}'))

    assert_equal "US", user.country
  end

  # A bad date must not be the reason somebody cannot sign in.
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

    # Demoted later, then signs in again: stays demoted.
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

  # Normal case, not an edge case: without the `email` scope, `sub` is the
  # only identifier guaranteed to arrive.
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

  # Guards against the front gate's typed email (sent as unverified
  # `login_hint`) ever reaching the bootstrap list — only the provider's
  # own claim counts, or anyone could type their way to admin.
  test "only the provider's own email can put an account on the bootstrap list" do
    with_bootstrap_admins("annabel@hackclub.com") do
      impostor = User.from_omniauth(auth_hash(uid: "ident!impostor", email: "stranger@example.com"))

      assert impostor.role_participant?
      assert_not impostor.admin?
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

  # --- The guild ----------------------------------------------------------

  test "everybody is dealt a guild at creation, whatever else is set" do
    user = create_user

    assert_includes Onboarding::GUILD_NAMES, user.guild
  end

  # A guild you can leave by refreshing is not a guild.
  test "a guild is never re-rolled" do
    user = create_user
    dealt = user.guild

    user.update!(username: "bramric")
    user.save!

    assert_equal dealt, user.reload.guild
  end

  test "all four come up over enough deals" do
    dealt = 200.times.map { create_user.guild }.uniq

    assert_equal Onboarding::GUILD_NAMES.sort, dealt.sort
  end

  # Nobody types this, so the only way a wrong one arrives is a bug, and a bug
  # must not be able to write one.
  test "a guild that is not one of the four is refused" do
    user = create_user

    assert_not user.update(guild: "Dragon")
    assert_includes Onboarding::GUILD_NAMES, user.reload.guild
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
