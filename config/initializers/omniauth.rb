# frozen_string_literal: true

require Rails.root.join("lib/omniauth/strategies/hackatime")

# Scopes we ask Hack Club Auth for. `slack_id` and `verification_status` are
# Hack Club custom scopes and may be refused for community (non-HQ) apps — the
# app degrades gracefully if so, leaving those columns null. See RESEARCH.md §2.
HACK_CLUB_OIDC_SCOPES = %i[openid profile email slack_id verification_status].freeze

hca = Rails.application.config.hack_club_auth
hackatime = Rails.application.config.hackatime
app_url = Rails.application.config.app_url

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

# Never render a provider's raw error text to the user; route through our own
# failure action instead. Resolved lazily so this initializer does not force
# the controller to load before eager loading.
OmniAuth.config.on_failure = ->(env) { SessionsController.action(:failure).call(env) }

# Without this, OmniAuth re-raises in dev/test and we never exercise the real
# failure path.
OmniAuth.config.failure_raise_out_environments = []
