# frozen_string_literal: true

# Bounces a browser onto the one origin this app is registered under.
#
# This exists because of a specific, silent failure. `redirect_uri` is pinned
# to `APP_URL` (it has to be, since the provider matches it exactly against
# the redirect URI registered for the client) but nothing stopped you *browsing*
# the app on a different origin. Open `http://127.0.0.1:3000`, press sign in,
# and:
#
#   1. the request phase mints `omniauth.state` into a session cookie, which
#      the browser files under the host `127.0.0.1`;
#   2. the provider sends the visitor back to `localhost:3000`, because that is
#      the registered redirect URI;
#   3. `localhost` is a different cookie jar, so the callback arrives with no
#      session, no stored state, and dies as `csrf_detected`.
#
# The two are the same machine and the same server, which is exactly why this
# is so hard to see: nothing in the log says "wrong host", it says "Invalid
# 'state' parameter", which reads like a CSRF attack or a broken provider.
#
# Rather than detect the mismatch at the callback, when it is already too late,
# make it impossible to be on the wrong origin in the first place. A GET to any
# other host is redirected to the same path on `APP_URL` before OmniAuth's
# middleware ever runs, so the session cookie is minted on the host the
# provider will return to.
#
# Unsafe methods are deliberately *not* redirected: there is nothing sensible
# to do with a POST body across a cookie-jar boundary, and once GETs are
# canonical there is no page on the wrong origin left to post from.
class CanonicalHost
  # The health check answers to whatever the load balancer dials it on, which
  # is frequently an IP. Bouncing it would turn a working deploy into a failing
  # one for no gain.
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
