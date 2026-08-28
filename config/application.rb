require_relative "boot"

require "rails/all"
require_relative "../lib/webhook_token_in_path"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module V2
  class Application < Rails::Application
    config.load_defaults 8.1

    # `omniauth` ignored: Zeitwerk would camelize it to `Omniauth`, but the
    # gem's namespace is `OmniAuth`. Required explicitly from
    # config/initializers/omniauth.rb instead (needed anyway since the
    # middleware stack builds before autoloading is available).
    config.autoload_lib(ignore: %w[assets tasks omniauth])

    # Before ActionDispatch::Static so static files in public/ get gzipped too
    # (the map SVG is 793KB → 265KB gzipped, served on the home page). No
    # Thruster/proxy in front of Puma here, so the app can't assume gzip
    # happens upstream.
    config.middleware.insert_before ActionDispatch::Static, Rack::Deflater

    # Before the logger so the secret is stripped from the path before it
    # could get logged. See lib/webhook_token_in_path.rb.
    config.middleware.insert_before Rails::Rack::Logger, WebhookTokenInPath

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
