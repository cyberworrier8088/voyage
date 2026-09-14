# frozen_string_literal: true

# Without this, signing in from 127.0.0.1 mints a cookie there while the provider redirects to localhost.
class CanonicalHost
  SKIP_PATHS = [ "/up" ].freeze

  def initialize(app, canonical_url)
    @app = app
    @canonical = URI.parse(canonical_url) if canonical_url.present?
  end

  def call(env)
    request = Rack::Request.new(env)
    return @app.call(env) unless redirect?(request)

    target = @canonical.dup
    target.path = request.path
    target.query = request.query_string.presence

    [ 302, { "location" => target.to_s, "content-type" => "text/plain" },
      [ "This app is served at #{@canonical}. Redirecting.\n" ] ]
  end

  private

  def redirect?(request)
    return false if @canonical.nil?
    # Unsafe methods (POST etc.) aren't redirected: a request body can't sensibly cross a cookie-jar boundary.
    return false unless request.get? || request.head?
    return false if SKIP_PATHS.include?(request.path)

    request.host != @canonical.host || request.port != @canonical.port
  end
end
