# frozen_string_literal: true

Rails.application.configure do
  origin = Rails.application.config.app_url
  origin = origin.sub(/\Ahttp:/, "https:") if config.force_ssl
  config.action_cable.allowed_request_origins = [ origin, %r{\Ahttps?://(localhost|127\.0\.0\.1)(:\d+)?\z} ]
end
