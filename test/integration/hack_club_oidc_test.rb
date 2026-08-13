# frozen_string_literal: true

require "test_helper"

# Everything else in the suite signs in through `OmniAuth.config.mock_auth`,
# which hands the controller a finished AuthHash and never runs the strategy at
# all. That is the right trade for a test about projects, and it is exactly why
# a broken handshake stayed green for so long: the code that actually talks to
# Hack Club Auth had no test over it.
#
# This file turns test mode off and drives the real
# `omniauth_openid_connect` strategy end to end, with only the network stubbed:
# discovery, JWKS, the token endpoint and userinfo all answer the way the live
# provider answers, down to the RS256 signature on the ID token.
class HackClubOidcTest < ActionDispatch::IntegrationTest
  ISSUER = Rails.application.config.hack_club_auth.base_url
  CLIENT_ID = Rails.application.config.hack_club_auth.client_id
  CALLBACK = "#{Rails.application.config.app_url}/auth/hack_club/callback"

  setup do
    OmniAuth.config.test_mode = false
    # The test environment leaves forgery protection off, which also stops
    # Rails emitting the `csrf-token` meta tag. The request phase is guarded by
    # `OmniAuth::AuthenticityTokenProtection` against that very token, so a test
    # of the handshake has to turn it back on or it is testing a gate that
    # isn't there.
    @forgery_protection = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    @signing_key = OpenSSL::PKey::RSA.generate(2048)
    stub_discovery
    stub_jwks
  end

  teardown do
    OmniAuth.config.test_mode = true
    ActionController::Base.allow_forgery_protection = @forgery_protection
  end

  # --- The happy path ----------------------------------------------------

  test "a first-time visitor completes the handshake and gets an account" do
    stub_token
    stub_userinfo

    assert_difference "User.count", 1 do
      complete_handshake
    end

    user = User.last

    assert_equal "ident!heidi", user.hca_id
    assert_equal "Heidi Trashworth", user.name
    assert_equal "verified", user.verification_status
    assert user.ysws_eligible

    # And the whole point of signing in: they end up somewhere they can act.
    assert_response :success
    assert_equal onboarding_path(step: "character"), path
  end

  # The claims this client actually receives today, which is fewer than the
  # stub above: `name` is bound to the `profile` scope on the provider and we
  # are not registered for it. Sign-in still has to work, and the account still
  # has to be usable — which is what `character_name` is for. The fallback goes
  # through the email, and past it if even that is missing.
  test "a nameless account still signs in and is still usable" do
    stub_token
    stub_userinfo(claims: { sub: "ident!nameless", email: "nameless@example.com",
                            verification_status: "needs_submission" })

    complete_handshake
    user = User.find_by(hca_id: "ident!nameless")

    assert_not_nil user
    assert_nil user.name
    assert_equal "nameless@example.com", user.email
    assert_equal "nameless@example.com", user.display_name

    user.update!(character_name: "Bramwyn")

    assert_equal "Bramwyn", user.reload.display_name
  end

  test "an account with no claims but a subject is still given a usable name" do
    stub_token
    stub_userinfo(claims: { sub: "ident!bare" })

    complete_handshake

    assert_equal "ident!bare", User.find_by(hca_id: "ident!bare").display_name
  end

  test "a returning visitor re-finds their row rather than making a second one" do
    existing = create_user(hca_id: "ident!heidi", name: "Old Name")
    stub_token
    stub_userinfo

    assert_no_difference "User.count" do
      complete_handshake
    end

    assert_equal "Heidi Trashworth", existing.reload.name
  end

  # --- The paths that must not sign anyone in ----------------------------

  test "a denied consent screen lands on the failure page, signed out" do
    start_handshake
    get "/auth/hack_club/callback", params: { error: "access_denied", state: @state }

    assert_signed_out
    assert_match(/cancelled/i, @alert)
  end

  # The reason has to survive to the user. It did not before: `on_failure`
  # calls the controller directly instead of going through
  # `OmniAuth::FailureEndpoint`, so `params[:message]` was always blank and
  # every failure — cancelled, timed out, misconfigured — produced the same
  # shrug. The reason is on `request.env`, and this is what proves we read it.
  test "a state that does not match the session says so, in words that help" do
    start_handshake
    stub_token
    stub_userinfo

    get "/auth/hack_club/callback", params: { code: "abc", state: "not-the-state" }

    assert_signed_out
    # The overwhelmingly common cause is a session minted on another origin, so
    # the copy names the origin the app is actually served on.
    assert_match Rails.application.config.app_url, @alert
    assert_match(/cookies/i, @alert)
  end

  test "a callback with no state at all is refused" do
    start_handshake
    get "/auth/hack_club/callback", params: { code: "abc" }

    assert_signed_out
  end

  test "a token endpoint that rejects the code does not sign anyone in" do
    start_handshake
    stub_request(:post, "#{ISSUER}/oauth/token")
      .to_return(status: 400, body: { error: "invalid_grant" }.to_json,
                 headers: { "Content-Type" => "application/json" })

    assert_no_difference "User.count" do
      finish_handshake
    end

    assert_signed_out
  end

  # An ID token signed by someone else is the whole reason we verify at all.
  test "an ID token signed by the wrong key is refused" do
    start_handshake
    stub_token(key: OpenSSL::PKey::RSA.generate(2048))
    stub_userinfo

    assert_no_difference "User.count" do
      finish_handshake
    end

    assert_signed_out
  end

  private

  # --- Driving the flow --------------------------------------------------

  # The request phase is POST-only and CSRF-protected, so this goes through the
  # real front gate rather than hand-rolling a session: that is what puts
  # `omniauth.state` and `omniauth.nonce` in the session, and the callback
  # cannot be tested without them.
  def start_handshake(login_hint: nil)
    get root_path
    token = css_select("meta[name=csrf-token]").first["content"]

    post "/auth/hack_club", params: { authenticity_token: token, login_hint: login_hint }.compact

    assert_response :redirect
    @authorize_uri = URI.parse(response.location)
    query = Rack::Utils.parse_query(@authorize_uri.query)
    @state = query["state"]
    @nonce = query["nonce"]
    query
  end

  def finish_handshake
    get "/auth/hack_club/callback", params: { code: "auth-code", state: @state }
    follow_redirect! while response.redirect?
  end

  def complete_handshake
    start_handshake
    finish_handshake
  end

  # Captures the alert on the way past, because following the redirect to the
  # end consumes the flash.
  def assert_signed_out
    @alert = flash[:alert]
    follow_redirect! while response.redirect?
    get projects_path

    assert_redirected_to root_path, "the visitor should not have a session"
  end

  # --- The provider ------------------------------------------------------

  def stub_discovery
    stub_request(:get, "#{ISSUER}/.well-known/openid-configuration")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: {
                   issuer: ISSUER,
                   authorization_endpoint: "#{ISSUER}/oauth/authorize",
                   token_endpoint: "#{ISSUER}/oauth/token",
                   revocation_endpoint: "#{ISSUER}/oauth/revoke",
                   introspection_endpoint: "#{ISSUER}/oauth/introspect",
                   userinfo_endpoint: "#{ISSUER}/oauth/userinfo",
                   jwks_uri: "#{ISSUER}/oauth/discovery/keys",
                   scopes_supported: %w[openid profile phone birthdate],
                   response_types_supported: %w[code],
                   response_modes_supported: %w[query fragment form_post],
                   grant_types_supported: %w[authorization_code client_credentials refresh_token],
                   token_endpoint_auth_methods_supported: %w[client_secret_basic client_secret_post],
                   subject_types_supported: %w[public],
                   id_token_signing_alg_values_supported: %w[RS256],
                   claim_types_supported: %w[normal]
                 }.to_json)
  end

  def stub_jwks
    jwk = JSON::JWK.new(@signing_key.public_key, kid: "test-key")
    stub_request(:get, "#{ISSUER}/oauth/discovery/keys")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: { keys: [ jwk ] }.to_json)
  end

  # The body is built lazily, at request time: the nonce it has to echo back is
  # not minted until the request phase runs, which is after this stub is
  # registered.
  def stub_token(key: nil)
    stub_request(:post, "#{ISSUER}/oauth/token").to_return do
      {
        status: 200, headers: { "Content-Type" => "application/json" },
        body: {
          access_token: "idntk.testtoken",
          token_type: "Bearer",
          expires_in: 15_778_800,
          refresh_token: "idnrf.testtoken",
          scope: "openid email verification_status",
          id_token: id_token(key: key || @signing_key)
        }.to_json
      }
    end
  end

  # What the provider sends back. The default is a fully-populated identity —
  # what this app *would* receive if it were registered for `profile` — so the
  # happy path exercises the whole mapping. Tests that care about the thinner
  # payload we get today pass their own.
  def claims
    @claims ||= {
      sub: "ident!heidi",
      name: "Heidi Trashworth",
      verification_status: "verified",
      ysws_eligible: true
    }
  end

  def id_token(key: @signing_key)
    jwt = JSON::JWT.new(
      claims.merge(
        iss: ISSUER,
        aud: CLIENT_ID,
        exp: 10.minutes.from_now.to_i,
        iat: Time.current.to_i,
        nonce: @nonce
      )
    )
    jwt.kid = "test-key"
    jwt.sign(key, :RS256).to_s
  end

  def stub_userinfo(claims: nil)
    @claims = claims if claims
    stub_request(:get, "#{ISSUER}/oauth/userinfo")
      .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                 body: self.claims.to_json)
  end
end
