require_relative "boot"

require "rails/all"
require_relative "../lib/webhook_token_in_path"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module V2
  class Application < Rails::Application
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    # `omniauth` is excluded because Zeitwerk would camelize the directory to
    # `Omniauth`, while the gem's namespace is `OmniAuth`. The strategy is
    # required explicitly from config/initializers/omniauth.rb instead, which
    # it has to be anyway: the middleware stack is built before autoloading
    # is available.
    config.autoload_lib(ignore: %w[assets tasks omniauth])

    # Before `ActionDispatch::Static`, so it reaches the files in `public/` and
    # not only the rendered pages. The map is 793KB of SVG that gzips to 265KB,
    # and it is the first thing on the home page: shipping it uncompressed is
    # half a megabyte spent on a phone for nothing.
    #
    # Thruster would do this in front of Puma, but nothing in this repo starts
    # it (no Dockerfile, no production Procfile) so the app cannot assume it
    # is there. Deflater honours `Accept-Encoding` and skips what is already
    # encoded, so it stays correct if a proxy is added later.
    config.middleware.insert_before ActionDispatch::Static, Rack::Deflater

    # Before the logger, not merely before the router: the middleware exists to
    # take a secret out of the path, and it has only done that if it runs before
    # the line that would have printed it. See lib/webhook_token_in_path.rb.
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
