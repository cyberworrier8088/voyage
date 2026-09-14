# frozen_string_literal: true

require Rails.root.join("lib/omniauth/strategies/hackatime")
require Rails.root.join("lib/canonical_host")

# Scopes for Hack Club Auth. A scope not registered with Doorkeeper makes it
# refuse the *whole* request with `invalid_scope` (no partial grant) — probe
# registration via the token endpoint's `client_credentials` grant (400 =
# refused, 422 = accepted); docs/integrations.md has the script.
#
# Registered != useful: `name` requires `scope: :profile` to actually return
# anything (tick `profile` at https://auth.hackclub.com/developer_apps, then
# add it via HACKCLUB_SCOPES). `birthdate`/`address` feed the Airtable export
# (Birthday/Country) but aren't in the default since not every registration
# has them — add via HACKCLUB_SCOPES if yours does. `phone`/`slack_id` are
# accepted but unused.
#
# HACKCLUB_SCOPES is additive, not a replacement: `email` is required (admin
# bootstrap, Airtable export, Slack::Directory lookup all depend on it) so
# it's always unioned in regardless of what's configured.
HACK_CLUB_OIDC_DEFAULT_SCOPES = %w[openid email verification_status].freeze

HACK_CLUB_OIDC_SCOPES =
  (HACK_CLUB_OIDC_DEFAULT_SCOPES + ENV.fetch("HACKCLUB_SCOPES", "").split)
    .uniq.map(&:to_sym).freeze

hca = Rails.application.config.hack_club_auth
hackatime = Rails.application.config.hackatime
app_url = Rails.application.config.app_url

# Must run before OmniAuth: browser needs to be on the registered origin
# before the request phase mints its state cookie, or sign-in fails as
# `csrf_detected`. See lib/canonical_host.rb.
#
# CANONICAL_HOST_REDIRECT=true opts in outside dev — only safe once a proxy
# in front forwards the original host, or this loops.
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

# Request phase must be a POST with a CSRF token to prevent a third-party
# page from kicking users through a login round-trip — every "sign in"/
# "connect" control in the views is a button_to, not a link_to.
OmniAuth.config.allowed_request_methods = [ :post ]
OmniAuth.config.request_validation_phase = OmniAuth::AuthenticityTokenProtection.new(key: :_csrf_token)

OmniAuth.config.logger = Rails.logger

# Reloader doesn't watch config/initializers, so edits here need a restart
# to take effect. Log what this process is actually sending to catch that.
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
