# frozen_string_literal: true

# config.public_file_server.headers applies to all of public/, but only /assets is digest-stamped.
# Everything else (map art, emotes, figures) keeps its URL when replaced, so it gets a short cache
# unless the request carries the file's current WorldMap.versioned digest.
class PublicFileCache
  HEADER = "public, max-age=300, stale-while-revalidate=86400"

  def initialize(app)
    @app = app
  end

  def call(env)
    status, headers, body = @app.call(env)
    header = static_header
    if header && headers["cache-control"] == header && !immutable?(env)
      headers["cache-control"] = HEADER
    end
    [ status, headers, body ]
  end

  private

  def static_header = Rails.application.config.public_file_server.headers&.dig("cache-control")

  def immutable?(env)
    path = env["PATH_INFO"].to_s
    return true if path.start_with?("/assets/")

    query = env["QUERY_STRING"].to_s
    query.start_with?("v=") && WorldMap.versioned(path) == "#{path}?#{query}"
  rescue SystemCallError
    false
  end
end
