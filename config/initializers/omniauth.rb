# frozen_string_literal: true

require Rails.root.join("lib/omniauth/strategies/hackatime")
require Rails.root.join("lib/canonical_host")

# Scopes we ask Hack Club Auth for. Get this wrong and *nobody* signs in:
# Doorkeeper refuses the entire authorization request with `invalid_scope`
# ("The requested scope is invalid, unknown, or malformed") rather than granting
# what it can, so there is no partial success and no degradation to fall back on.
#
# Two separate questions get tangled here, and answering only the first is how
# this app ended up with users who have no name.
#
# **Which scopes may we send?** Doorkeeper validates the request against the
# *application's own* registered scope list, falling back to the server-wide
# default only when the application has none. So neither the docs (what a
# community app is *allowed* to register for) nor `scopes_supported` in the
# discovery document (the server-wide default) describes this client. Only the
# registration does. Probe it — the token endpoint's `client_credentials` grant
# validates scopes immediately, and a bogus scope is the control:
#
#   400 `invalid_scope`  refused           422  accepted, grant failed later
#
# Measured against the live client id, 12 Aug 2026: `openid`, `email`, `name`,
# `verification_status`, `phone`, `birthdate` and `address` are accepted;
# `profile` and `slack_id` are refused. RESEARCH.md §2 has the script.
#
# **Which scope carries the claim we want?** This is the part that was missed.
# The provider's OIDC claim table (`hackclub/auth`,
# `config/initializers/doorkeeper_openid_connect.rb`) binds every claim to a
# scope, and it reads:
#
#   normal_claim(:name, scope: :profile) { ... }
#
# There is no claim bound to `scope: :name` at all. `name` is real, and it is a
# scope of the *REST API* (`GET /api/v1/me`, see `app/models/oauth_scope.rb`) —
# over OIDC it is accepted, granted, and returns nothing. So `name` is not in
# the list below despite being registered: asking for it puts "See your name" on
# the consent screen and then hands us nothing, which is worse than not asking.
#
# `email` and `email_verified` bind to `scope: :email`, which is registered as
# of 12 Aug 2026 and is why it is asked for here. `email` is its own scope —
# `profile` carries `name`, `given_name`, `family_name`, `nickname` and
# `updated_at`, and no address — so the two are ticked separately.
#
# **Names still need one more tick.** `profile` is inside
# `OAuthScope::COMMUNITY_ALLOWED`, so this app is entitled to it, but the
# registration does not have it yet and the probe still answers 400. Tick it at
# https://auth.hackclub.com/developer_apps, then set
# `HACKCLUB_SCOPES="openid profile email verification_status"` and restart.
# Adding `profile` here *before* registering for it does not get you the name;
# it takes sign-in down for everybody, because Doorkeeper refuses the entire
# authorization request with `invalid_scope` rather than granting what it can.
# There is no partial success to degrade from.
#
# `slack_id` is the same shape and the same fix, and nothing reads it yet.
# `User.from_omniauth` reads every claim with `raw.key?`, so a claim that never
# arrives leaves its column alone rather than breaking sign-in.
#
# `phone`, `birthdate` and `address` are accepted and deliberately not asked
# for: nothing in the app reads them, and a date of birth we have no use for is
# not free just because it is on offer.
HACK_CLUB_OIDC_SCOPES =
  ENV.fetch("HACKCLUB_SCOPES", "openid email verification_status").split.map(&:to_sym).freeze

hca = Rails.application.config.hack_club_auth
hackatime = Rails.application.config.hackatime
app_url = Rails.application.config.app_url

# Before OmniAuth, on purpose: this has to have moved the browser onto the
# registered origin *before* the request phase mints a state cookie. See
# lib/canonical_host.rb for the failure it prevents — it is the one that took
# sign-in down, and it announces itself as `csrf_detected`, which sends you
# looking at CSRF configuration instead of at the address bar.
#
# Development by default, because that is where two names for the same machine
# (`localhost` and `127.0.0.1`) are a live hazard. Off in test, where the host
# is `www.example.com` and there is no provider to satisfy. Opt in elsewhere
# with `CANONICAL_HOST_REDIRECT=true`, and only once you have checked that a
# proxy in front of the app forwards the host it was dialled on — if it does
# not, this loops.
if Rails.env.development? || ENV["CANONICAL_HOST_REDIRECT"] == "true"
  Rails.application.config.middleware.use CanonicalHost, app_url
end

Rails.application.config.middleware.use OmniAuth::Builder do
  # Authorization code flow. thirdrail's snippet uses the implicit
  # (`response_type: :id_token`) flow, but the live discovery document
  # advertises only `"response_types_supported": ["code"]`, so code flow is
  # what the provider actually supports.
  provider :openid_connect,
           name: :hack_club,
           issuer: hca.base_url,
           discovery: true,
           scope: HACK_CLUB_OIDC_SCOPES,
           response_type: :code,
           client_options: {
             identifier: hca.client_id,
             secret: hca.client_secret,
             redirect_uri: "#{app_url}/auth/hack_club/callback"
           }

  provider :hackatime,
           hackatime.client_id,
           hackatime.client_secret,
           client_options: {
             site: hackatime.base_url,
             authorize_url: "/oauth/authorize",
             token_url: "/oauth/token"
           },
           redirect_uri: "#{app_url}/auth/hackatime/callback"
end

# Request phase must be a POST carrying a CSRF token, so a third-party page
# cannot kick our users through a login round-trip. This is why every "sign
# in"/"connect" control in the views is a button_to, not a link_to.
OmniAuth.config.allowed_request_methods = [ :post ]
OmniAuth.config.request_validation_phase = OmniAuth::AuthenticityTokenProtection.new(key: :_csrf_token)

OmniAuth.config.logger = Rails.logger

# Editing this file has no effect on a running server: initializers run once at
# boot, and Rails' reloader watches `app/` and `lib/`, not `config/initializers`.
# That has already cost hours here — you change the scope list, the editor shows
# the new one, and the provider keeps refusing the old one, which looks exactly
# like the new list being wrong.
#
# So in development, every request phase says what *this process* is actually
# sending, and how old the process is. If the log disagrees with the file, the
# answer is a restart and not another scope.
if Rails.env.development?
  booted_at = Time.current

  OmniAuth.config.before_request_phase = lambda do |env|
    next unless env["omniauth.strategy"].respond_to?(:name)
    next unless env["omniauth.strategy"].name.to_s == "hack_club"

    Rails.logger.info(
      "[hack_club] this process sends scope=#{HACK_CLUB_OIDC_SCOPES.join(' ')} " \
      "(booted #{booted_at.strftime('%H:%M:%S')}, #{(Time.current - booted_at).to_i}s ago). " \
      "If that is not what config/initializers/omniauth.rb says, restart the server."
    )
  end
end

# Never render a provider's raw error text to the user; route through our own
# failure action instead. Resolved lazily so this initializer does not force
# the controller to load before eager loading.
OmniAuth.config.on_failure = ->(env) { SessionsController.action(:failure).call(env) }

# Without this, OmniAuth re-raises in dev/test and we never exercise the real
# failure path.
OmniAuth.config.failure_raise_out_environments = []
