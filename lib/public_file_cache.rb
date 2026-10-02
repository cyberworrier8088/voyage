# frozen_string_literal: true

# config.public_file_server.headers applies to all of public/, but only /assets is digest-stamped.
# Everything else (map art, emotes, figures) keeps its URL when replaced, so it gets a short cache.
class PublicFileCache
  HEADER = "public, max-age=300, stale-while-revalidate=86400"

  def initialize(app)
    @app = app
  end

  def call(env)
    status, headers, body = @app.call(env)
    header = static_header
    if header && !env["PATH_INFO"].to_s.start_with?("/assets/") && headers["cache-control"] == header
      headers["cache-control"] = HEADER
    end
    [ status, headers, body ]
  end

  private

  def static_header = Rails.application.config.public_file_server.headers&.dig("cache-control")
end
