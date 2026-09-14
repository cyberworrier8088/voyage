# frozen_string_literal: true

# Provider configuration, mirrors docs/integrations.md.
#
# `01_` prefix forces load order: initializers run alphabetically and
# omniauth.rb reads these values while building the middleware stack.

Rails.application.config.app_url = ENV.fetch("APP_URL", "http://localhost:3000").chomp("/")

# --- Hack Club Auth (OIDC) ------------------------------------------------
Rails.application.config.hack_club_auth = ActiveSupport::OrderedOptions.new
Rails.application.config.hack_club_auth.client_id = ENV["HACKCLUB_CLIENT_ID"].presence
Rails.application.config.hack_club_auth.client_secret = ENV["HACKCLUB_CLIENT_SECRET"].presence
Rails.application.config.hack_club_auth.base_url =
  ENV.fetch("HACKCLUB_AUTH_URL", "https://auth.hackclub.com").chomp("/")

# --- Hackatime (OAuth2) ---------------------------------------------------
Rails.application.config.hackatime = ActiveSupport::OrderedOptions.new
Rails.application.config.hackatime.client_id = ENV["HACKATIME_CLIENT_ID"].presence
Rails.application.config.hackatime.client_secret = ENV["HACKATIME_CLIENT_SECRET"].presence
Rails.application.config.hackatime.base_url =
  ENV.fetch("HACKATIME_URL", "https://hackatime.hackclub.com").chomp("/")

# --- Slack (bot, outbound only) -------------------------------------------
# Outbound only, no inbound webhook/Events API to verify. See Slack::Client.
# Credentials first, ENV second, so a host injecting secrets via env vars
# doesn't also need the master key.
Rails.application.config.slack = ActiveSupport::OrderedOptions.new
Rails.application.config.slack.base_url =
  ENV.fetch("SLACK_API_URL", "https://slack.com/api").chomp("/")
# Never set in test: half the suite asserts behavior with no bot token, and
# that must not depend on a real token being present on the machine.
Rails.application.config.slack.token =
  unless Rails.env.test?
    Rails.application.credentials.dig(:slack, :bot_token).presence ||
      ENV["SLACK_BOT_TOKEN"].presence
  end

# --- Airtable (export, outbound only) -------------------------------------
# One PAT for both writing records and creating tables (`bin/rails
# airtable:setup`). Same credentials-first, never-in-test rule as Slack.
Rails.application.config.airtable = ActiveSupport::OrderedOptions.new
Rails.application.config.airtable.base_url =
  ENV.fetch("AIRTABLE_API_URL", "https://api.airtable.com").chomp("/")
Rails.application.config.airtable.base_id = ENV["AIRTABLE_BASE_ID"].presence
Rails.application.config.airtable.users_table = ENV.fetch("AIRTABLE_USERS_TABLE", "Users")
Rails.application.config.airtable.transactions_table =
  ENV.fetch("AIRTABLE_TRANSACTIONS_TABLE", "Transactions")
# Milestone columns are named "<prefix> - voyageSomething" so a base shared
# between programmes can tell whose checkpoint is whose.
# YSWS submission base is separate from the export base above and is the
# programme's, not ours; only approved submissions reach it, and the table
# name is fixed since it's the programme's table to name, not ours.
Rails.application.config.airtable.ysws_base_id = ENV["AIRTABLE_YSWS_BASE_ID"].presence
Rails.application.config.airtable.ysws_table =
  ENV.fetch("AIRTABLE_YSWS_TABLE", "YSWS Project Submission")
Rails.application.config.airtable.field_prefix = ENV.fetch("AIRTABLE_FIELD_PREFIX", "Loops")
# Second-pass review page: the URL prefix that turns the Unified DB record id
# (filled into an Airtable field by an automation) into a link.
Rails.application.config.airtable.unified_db_url_prefix =
  ENV["UNIFIED_DB_URL_PREFIX"].presence
Rails.application.config.airtable.pat =
  unless Rails.env.test?
    Rails.application.credentials.dig(:airtable, :pat).presence || ENV["AIRTABLE_PAT"].presence
  end

# --- Joe, the fraud review service (outbound, plus one webhook back) ------
# Reads Hackatime time tracked against a submission and rules on legitimacy.
# Scoped to one event id; the API key is checked against it on every
# request, so a key for another programme fails closed.
#
# `webhook_token` guards the one inbound route. Joe signs nothing, so the
# secret lives in the URL Joe is configured to call; unset means the route
# is open (dev only — see the production guard below).
Rails.application.config.fraud = ActiveSupport::OrderedOptions.new
Rails.application.config.fraud.base_url =
  ENV.fetch("FRAUD_API_URL", "https://joe.fraud.hackclub.com").chomp("/")
Rails.application.config.fraud.event_id = ENV.fetch("FRAUD_EVENT_ID", "boot-ysws")
Rails.application.config.fraud.api_key =
  unless Rails.env.test?
    Rails.application.credentials.dig(:fraud, :api_key).presence || ENV["FRAUD_API_KEY"].presence
  end
# Joe signs the webhook with the same key the app calls it with; token
# defaults to the API key, FRAUD_WEBHOOK_TOKEN only overrides it.
Rails.application.config.fraud.webhook_token =
  ENV["FRAUD_WEBHOOK_TOKEN"].presence || Rails.application.config.fraud.api_key
# Explicit opt-out: closes the route rather than leaving it open when
# callbacks aren't expected.
Rails.application.config.fraud.webhook_disabled = ENV["FRAUD_WEBHOOK_DISABLED"].present?
# Where an admin reads the time tracking behind a submission.
Rails.application.config.fraud.telescreen_url =
  ENV.fetch("TELESCREEN_URL", "https://telescreen.hackclub.com").chomp("/")

# Fail closed, loudly: a missing token is otherwise a silent no-op, since a
# failed DM send is deliberately never surfaced as an error to participants.
# SLACK_DISABLED makes running without the bot an explicit choice rather
# than the default state of a forgotten secret.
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

# Higher stakes than the Slack guard: this webhook is the one unauthenticated
# route in the app, and an "approved" outcome on it triggers
# Project#record_integrity! -> #release_reward!, which pays out. No token
# means the endpoint can't check anything, so a forgotten secret in
# production is a public payout button.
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

# Required (not defaulted) in production because every OAuth `redirect_uri`
# is built from it, and production checks the Host header against it too
# (see config/environments/production.rb).
if Rails.env.production? && ENV["APP_URL"].blank?
  raise <<~MESSAGE
    No APP_URL.

    Set it to the origin this app is reached on, scheme included, for example
    APP_URL=https://voyage.hackclub.com. It is the base of every OAuth
    redirect_uri and the Host production accepts requests for.
  MESSAGE
end
