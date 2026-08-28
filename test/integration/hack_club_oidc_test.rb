# frozen_string_literal: true

require "test_helper"

# Unlike the rest of the suite (which uses `OmniAuth.config.mock_auth` and
# never runs the strategy), this drives the real `omniauth_openid_connect`
# strategy end to end with only the network stubbed — discovery, JWKS, token
# endpoint and userinfo, including a real RS256-signed ID token.
class HackClubOidcTest < ActionDispatch::IntegrationTest
  ISSUER = Rails.application.config.hack_club_auth.base_url
  CLIENT_ID = Rails.application.config.hack_club_auth.client_id
  CALLBACK = "#{Rails.application.config.app_url}/auth/hack_club/callback"

  setup do
    OmniAuth.config.test_mode = false
    # Forgery protection is off in test env by default, which also disables
    # the csrf-token meta tag that OmniAuth::AuthenticityTokenProtection
    # checks — turn it on or the request-phase guard isn't actually tested.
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

    assert_response :success
    assert_equal onboarding_path(step: "character"), path
  end

  # We're not registered for the `profile` scope, so `name` is absent in
  # practice; display_name falls back to email, then character_name.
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

  # Regression: `on_failure` used to call the controller directly instead of
  # `OmniAuth::FailureEndpoint`, so `params[:message]` was blank for every
  # failure. The real reason lives on `request.env` — this proves we read it.
  test "a state that does not match the session says so, in words that help" do
    start_handshake
    stub_token
    stub_userinfo

    get "/auth/hack_club/callback", params: { code: "abc", state: "not-the-state" }

    assert_signed_out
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

  # Goes through the real POST/CSRF-protected request phase rather than
  # hand-rolling a session, since that's what puts omniauth.state/nonce in
  # the session for the callback to check.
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

  # Captured before following redirects, since that consumes the flash.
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

  # Body built lazily at request time — the nonce isn't minted until the
  # request phase runs, after this stub is registered.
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

  # Default is a fully-populated identity (as if registered for `profile`),
  # so the happy path exercises the whole mapping; tests wanting the
  # thinner payload actually received today pass their own.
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
