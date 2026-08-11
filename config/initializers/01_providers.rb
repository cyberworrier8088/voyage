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
