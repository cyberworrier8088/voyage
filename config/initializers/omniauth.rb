# frozen_string_literal: true

require Rails.root.join("lib/omniauth/strategies/hackatime")
require Rails.root.join("lib/canonical_host")

# Scopes we ask Hack Club Auth for. Get this wrong and *nobody* signs in:
# Doorkeeper refuses the whole authorization request with `invalid_scope`
# rather than granting what it can, so there is no partial success to fall
# back on. Never add a scope here before registering it.
#
# Doorkeeper validates against the *application's own* registered scope list,
# so neither the docs nor `scopes_supported` in the discovery document
# describes this client. Probe it with the token endpoint's
# `client_credentials` grant: 400 `invalid_scope` means refused, 422 means
# accepted. Measured 12 Aug 2026: `openid`, `email`, `name`,
# `verification_status`, `phone`, `birthdate` and `address` are accepted;
# `profile` and `slack_id` are refused. RESEARCH.md §2 has the script.
#
# Registered is not the same as useful. The provider binds `name` to
# `scope: :profile`, and nothing at all to `scope: :name`, so asking for `name`
# over OIDC puts "See your name" on the consent screen and returns nothing.
# To get names: tick `profile` at https://auth.hackclub.com/developer_apps,
# then set `HACKCLUB_SCOPES="openid profile email verification_status"` and
# restart. `slack_id` is the same shape, and nothing reads it yet.
#
# `birthdate` and `address` are read now: they are what the Airtable export
# reports as Birthday and Country. They stay out of the default all the same,
# because the default has to work on a registration that was never granted them,
# and a scope this client is not registered for takes sign-in down rather than
# returning nothing. A deployment whose registration covers them says so in
# HACKCLUB_SCOPES. `phone` nothing reads at all.
#
# Whatever a deployment sets, it is added to this list rather than replacing it.
# `email` carries the only email claim, and an account that arrives without one
# is not an admin however BOOTSTRAP_ADMIN_EMAILS is set, has no address for the
# Airtable export, and cannot be found in Slack by Slack::Directory. A
# HACKCLUB_SCOPES that happens to omit `email` is asking for extra claims, not
# asking to lose that one, so the union is what gets sent.
HACK_CLUB_OIDC_DEFAULT_SCOPES = %w[openid email verification_status].freeze

HACK_CLUB_OIDC_SCOPES =
  (HACK_CLUB_OIDC_DEFAULT_SCOPES + ENV.fetch("HACKCLUB_SCOPES", "").split)
    .uniq.map(&:to_sym).freeze

hca = Rails.application.config.hack_club_auth
hackatime = Rails.application.config.hackatime
app_url = Rails.application.config.app_url

# Before OmniAuth, on purpose: the browser has to be on the registered origin
# *before* the request phase mints a state cookie, or sign-in fails as
# `csrf_detected`, which sends you looking at CSRF config instead of the
# address bar. See lib/canonical_host.rb.
#
# Opt in elsewhere with `CANONICAL_HOST_REDIRECT=true`, and only once a proxy
# in front of the app forwards the host it was dialled on. If it does not, this
# loops.
if Rails.env.development? || ENV["CANONICAL_HOST_REDIRECT"] == "true"
  Rails.application.config.middleware.use CanonicalHost, app_url
end

Rails.application.config.middleware.use OmniAuth::Builder do
  # Code flow, not implicit: the live discovery document advertises only
  # `"response_types_supported": ["code"]`.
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

# Editing this file has no effect on a running server: the reloader watches
# `app/` and `lib/`, not `config/initializers`. So in development every request
# phase logs what *this process* is sending. If the log disagrees with the
# file, the answer is a restart and not another scope.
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

# Never render a provider's raw error text. Resolved lazily so this
# initializer does not force the controller to load before eager loading.
OmniAuth.config.on_failure = ->(env) { SessionsController.action(:failure).call(env) }

# Without this, OmniAuth re-raises in dev/test and we never exercise the real
# failure path.
OmniAuth.config.failure_raise_out_environments = []
