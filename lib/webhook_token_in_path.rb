# frozen_string_literal: true

# Rails filters query params from logs but never the path, so this token would otherwise leak into logs.
class WebhookTokenInPath
  HEADER = "HTTP_X_WEBHOOK_TOKEN"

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

  # ORIGINAL_FULLPATH/REQUEST_URI carry the same secret and are what some loggers/error reporters read.
  def rewrite(env, match)
    env[HEADER] = Rack::Utils.unescape(match[:token]) if env[HEADER].blank?

    %w[PATH_INFO ORIGINAL_FULLPATH REQUEST_URI].each do |key|
      next if env[key].blank?

      env[key] = env[key].sub("#{match[:path]}/#{match[:token]}", match[:path])
    end
  end
end
