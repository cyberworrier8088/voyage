# frozen_string_literal: true

# Moves a webhook secret out of the request path and into a header, before
# anything logs the path.
#
# Joe is configured with a URL and nothing else, so the token it sends is a
# path segment: `POST /webhooks/fraud/outcome/<token>`. Rails filters the query
# string out of the log line but never the path, so every callback would
# otherwise write the token — which is the fraud API key — into stdout and into
# any proxy's access log in plain text.
#
# Inserted before `Rails::Rack::Logger`, which is the whole point: by the time
# the logger reads `PATH_INFO`, the segment is gone and the token is in
# `X-Webhook-Token`, where `filter_parameters` cannot help but nothing prints it
# either. Routing sees the shortened path, and the controller reads the header.
#
# A caller that can set headers should send `X-Webhook-Token` and skip the path
# entirely; a header that is already present wins, and the path is left alone.
class WebhookTokenInPath
  HEADER = "HTTP_X_WEBHOOK_TOKEN"

  # Anchored on the one route that takes a token this way. A trailing slash is
  # tolerated because it is the kind of thing a hand-copied URL grows.
  PATTERN = %r{\A(?<path>/webhooks/fraud/outcome)/(?<token>[^/]+)/?\z}

  def initialize(app)
    @app = app
  end

  def call(env)
    match = PATTERN.match(env["PATH_INFO"].to_s)
    rewrite(env, match) if match

    @app.call(env)
  end

  private

  # `ORIGINAL_FULLPATH` and `REQUEST_URI` carry the same secret and are what
  # some loggers and error reporters read instead of `PATH_INFO`, so they are
  # rewritten too rather than left holding the old copy.
  def rewrite(env, match)
    env[HEADER] = Rack::Utils.unescape(match[:token]) if env[HEADER].blank?

    %w[PATH_INFO ORIGINAL_FULLPATH REQUEST_URI].each do |key|
      next if env[key].blank?

      env[key] = env[key].sub("#{match[:path]}/#{match[:token]}", match[:path])
    end
  end
end
