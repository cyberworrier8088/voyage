# frozen_string_literal: true

# Redirects GETs to the one origin the OAuth `redirect_uri` is pinned to,
# before OmniAuth's middleware runs. Without this, signing in from e.g.
# 127.0.0.1 mints the state cookie there while the provider returns to
# localhost — a different cookie jar — and the callback fails as
# `csrf_detected`. Unsafe methods (POST etc.) aren't redirected since a
# request body can't sensibly cross a cookie-jar boundary.
class CanonicalHost
  # Health checks hit whatever address the load balancer likes (often an
  # IP); redirecting them would fail a working deploy.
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
    return false unless request.get? || request.head?
    return false if SKIP_PATHS.include?(request.path)

    request.host != @canonical.host || request.port != @canonical.port
  end
end
