# frozen_string_literal: true

# Bounces a browser onto the one origin this app is registered under.
#
# `redirect_uri` is pinned to `APP_URL`, but nothing stopped you *browsing* the
# app on a different origin. Sign in from `http://127.0.0.1:3000` and the state
# cookie is minted under `127.0.0.1`, while the provider returns to
# `localhost:3000`, a different cookie jar. The callback arrives with no stored
# state and dies as `csrf_detected`, which reads like a broken provider rather
# than a wrong host.
#
# So a GET to any other host is redirected before OmniAuth's middleware runs,
# and the cookie is minted on the host the provider will return to. Unsafe
# methods are deliberately not redirected: there is nothing sensible to do with
# a POST body across a cookie-jar boundary.
class CanonicalHost
  # The load balancer dials the health check on whatever address it likes,
  # often an IP. Bouncing it would fail a working deploy.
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
