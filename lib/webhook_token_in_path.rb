# frozen_string_literal: true

# Joe's webhook sends its token as a path segment (`/webhooks/fraud/outcome/<token>`)
# rather than a header. Rails filters query params from logs but never the
# path, so the token would otherwise leak in plain text to stdout and proxy
# access logs. Moves it into `X-Webhook-Token` before `Rails::Rack::Logger`
# runs, so PATH_INFO is already shortened by the time anything logs it.
# A caller that can set headers should send X-Webhook-Token directly; an
# existing header wins and the path is left alone.
class WebhookTokenInPath
  HEADER = "HTTP_X_WEBHOOK_TOKEN"

  # Trailing slash tolerated — the kind of thing a hand-copied URL grows.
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

  # ORIGINAL_FULLPATH/REQUEST_URI carry the same secret and are what some
  # loggers/error reporters read instead of PATH_INFO.
  def rewrite(env, match)
    env[HEADER] = Rack::Utils.unescape(match[:token]) if env[HEADER].blank?

    %w[PATH_INFO ORIGINAL_FULLPATH REQUEST_URI].each do |key|
      next if env[key].blank?

      env[key] = env[key].sub("#{match[:path]}/#{match[:token]}", match[:path])
    end
  end
end
