# frozen_string_literal: true

# Provider configuration, kept in one place so RESEARCH.md has a single
# counterpart in code.
#
# The `01_` prefix is load order, not decoration: initializers run
# alphabetically and omniauth.rb reads these values while building the
# middleware stack.

Rails.application.config.app_url = ENV.fetch("APP_URL", "http://localhost:3000").chomp("/")

# --- Hack Club Auth (OIDC) ------------------------------------------------
Rails.application.config.hack_club_auth = ActiveSupport::OrderedOptions.new
Rails.application.config.hack_club_auth.client_id = ENV["HACKCLUB_CLIENT_ID"].presence
Rails.application.config.hack_club_auth.client_secret = ENV["HACKCLUB_CLIENT_SECRET"].presence
# thirdrail's convention: staging instance outside production.
Rails.application.config.hack_club_auth.base_url =
  ENV.fetch("HACKCLUB_AUTH_URL") do
    Rails.env.production? ? "https://auth.hackclub.com" : "https://hca.dinosaurbbq.org"
  end.chomp("/")

# --- Hackatime (OAuth2) ---------------------------------------------------
Rails.application.config.hackatime = ActiveSupport::OrderedOptions.new
Rails.application.config.hackatime.client_id = ENV["HACKATIME_CLIENT_ID"].presence
Rails.application.config.hackatime.client_secret = ENV["HACKATIME_CLIENT_SECRET"].presence
Rails.application.config.hackatime.base_url =
  ENV.fetch("HACKATIME_URL", "https://hackatime.hackclub.com").chomp("/")

# --- Slack (bot, outbound only) -------------------------------------------
#
# Three endpoints and no inbound half: no slash commands, no Events API, no
# public webhook, and therefore no request signature to verify. See
# Slack::Client.
#
# Credentials first and ENV second. The token is a workspace-wide secret and
# belongs in the encrypted file; the ENV name exists so a host that injects
# secrets as environment variables does not have to hold the master key too.
Rails.application.config.slack = ActiveSupport::OrderedOptions.new
Rails.application.config.slack.base_url =
  ENV.fetch("SLACK_API_URL", "https://slack.com/api").chomp("/")
#
# Never in the test environment, whatever is lying around in `.env` or in the
# credentials file. Half the suite asserts what happens when there is no bot,
# and those tests passing or failing must not depend on whether the person
# running them happens to have a working token on their machine.
Rails.application.config.slack.token =
  unless Rails.env.test?
    Rails.application.credentials.dig(:slack, :bot_token).presence ||
      ENV["SLACK_BOT_TOKEN"].presence
  end

# --- Airtable (export, outbound only) -------------------------------------
#
# One personal access token doing two jobs: writing records, and creating the
# tables it writes into (`bin/rails airtable:setup`). Same credentials-first
# order and the same never-in-test rule as Slack, for the same reason.
Rails.application.config.airtable = ActiveSupport::OrderedOptions.new
Rails.application.config.airtable.base_url =
  ENV.fetch("AIRTABLE_API_URL", "https://api.airtable.com").chomp("/")
Rails.application.config.airtable.base_id = ENV["AIRTABLE_BASE_ID"].presence
Rails.application.config.airtable.users_table = ENV.fetch("AIRTABLE_USERS_TABLE", "Users")
Rails.application.config.airtable.transactions_table =
  ENV.fetch("AIRTABLE_TRANSACTIONS_TABLE", "Transactions")
# The one place the programme name lives. Milestone columns are named
# "<prefix> - voyageSomething" so a base shared between programmes can tell
# whose checkpoint is whose.
# The YSWS submission base is a different base from the export above: it is the
# programme's, not this app's, and only approved submissions reach it. The table
# name is fixed because it is the programme's table and not ours to rename.
Rails.application.config.airtable.ysws_base_id = ENV["AIRTABLE_YSWS_BASE_ID"].presence
Rails.application.config.airtable.ysws_table =
  ENV.fetch("AIRTABLE_YSWS_TABLE", "YSWS Project Submission")
Rails.application.config.airtable.field_prefix = ENV.fetch("AIRTABLE_FIELD_PREFIX", "Loops")
Rails.application.config.airtable.pat =
  unless Rails.env.test?
    Rails.application.credentials.dig(:airtable, :pat).presence || ENV["AIRTABLE_PAT"].presence
  end

# --- Joe, the fraud review service (outbound, plus one webhook back) ------
#
# Public-facing this is "the integrity check": it reads the Hackatime time
# tracked against a submission and says whether it is legitimate. Everything
# in here is scoped to one event id, and the API key is checked against it on
# every request, so a key for another programme fails closed.
#
# `webhook_token` guards the one inbound route. Joe signs nothing, so the
# secret is in the URL Joe is configured to call, and the endpoint refuses
# anything without it. Unset means the route is open, which is only tolerable
# in development — see the production guard at the bottom of this file.
Rails.application.config.fraud = ActiveSupport::OrderedOptions.new
Rails.application.config.fraud.base_url =
  ENV.fetch("FRAUD_API_URL", "https://joe.fraud.hackclub.com").chomp("/")
Rails.application.config.fraud.event_id = ENV.fetch("FRAUD_EVENT_ID", "boot-ysws")
Rails.application.config.fraud.api_key =
  unless Rails.env.test?
    Rails.application.credentials.dig(:fraud, :api_key).presence || ENV["FRAUD_API_KEY"].presence
  end
# Joe signs the webhook with the same key the app calls it with, so the token
# defaults to the API key and FRAUD_WEBHOOK_TOKEN only exists to override it.
Rails.application.config.fraud.webhook_token =
  ENV["FRAUD_WEBHOOK_TOKEN"].presence || Rails.application.config.fraud.api_key
# The written-down choice to run without the webhook. Closes the route instead
# of opening it: a deployment that is not expecting callbacks wants them
# refused, not accepted from anybody.
Rails.application.config.fraud.webhook_disabled = ENV["FRAUD_WEBHOOK_DISABLED"].present?
# Where an admin is sent to read the time tracking behind a submission.
Rails.application.config.fraud.telescreen_url =
  ENV.fetch("TELESCREEN_URL", "https://telescreen.hackclub.com").chomp("/")

# Fail closed, loudly. A missing token is otherwise a silent no-op: every DM
# in the program stops and nothing anywhere says so, because a notification
# that cannot be sent is deliberately never an error a participant sees.
#
# The escape hatch is explicit rather than implicit. Running production without
# the bot is a legitimate choice, but it has to be a choice somebody made in
# writing, not the state a forgotten secret leaves behind.
if Rails.env.production? && Rails.application.config.slack.token.blank? &&
   ENV["SLACK_DISABLED"].blank?
  raise <<~MESSAGE
    No Slack bot token.

    Set credentials `slack.bot_token` (bin/rails credentials:edit) or the
    SLACK_BOT_TOKEN environment variable.

    To run without the bot on purpose, set SLACK_DISABLED=1. Every DM will be
    skipped and logged, and Slack handles will not be sourced.
  MESSAGE
end

# Fail closed, loudly, for the same reason as the Slack guard above and with
# more at stake. The webhook is the one route in the app that an unauthenticated
# caller can reach, and an outcome of "approved" on it releases a reward: it
# calls Project#record_integrity!, which calls #release_reward!, which pays.
# With no token the endpoint has nothing to check, so a production deployment
# that forgot the secret is a public payout button.
if Rails.env.production? && Rails.application.config.fraud.webhook_token.blank? &&
   !Rails.application.config.fraud.webhook_disabled
  raise <<~MESSAGE
    No fraud webhook token.

    Set credentials `fraud.api_key` (bin/rails credentials:edit), or the
    FRAUD_API_KEY environment variable, or FRAUD_WEBHOOK_TOKEN to use a
    different secret for the inbound route than for the outbound calls.

    To run without the webhook on purpose, set FRAUD_WEBHOOK_DISABLED=1. The
    route will refuse every request, and integrity outcomes will only ever
    reach the app when an admin looks them up.
  MESSAGE
end

# The one origin this deployment answers on, which production checks the Host
# header against (see config/environments/production.rb). Required there rather
# than defaulted, because every OAuth `redirect_uri` is built from it: a
# production app left on the localhost default cannot sign anybody in anyway,
# and would silently accept any Host while it failed.
if Rails.env.production? && ENV["APP_URL"].blank?
  raise <<~MESSAGE
    No APP_URL.

    Set it to the origin this app is reached on, scheme included, for example
    APP_URL=https://voyage.hackclub.com. It is the base of every OAuth
    redirect_uri and the Host production accepts requests for.
  MESSAGE
end
