# frozen_string_literal: true

# During a rolling deploy, pages from one image ask for digests that only the other image has.
# Serving the current build of the same asset keeps the page styled. no-store stops browsers and
# Thruster from caching that file under a digest URL whose real contents differ.
class StaleAssetFallback
  PREFIX = "/assets/"

  def initialize(app)
    @app = app
  end

  def call(env)
    current = current_path(env)
    return @app.call(env) unless current

    status, headers, body = @app.call(env.merge("PATH_INFO" => current))
    headers["cache-control"] = "no-store" if status == 200
    [ status, headers, body ]
  end

  private

  def current_path(env)
    path = env["PATH_INFO"].to_s
    return unless path.start_with?(PREFIX) && %w[GET HEAD].include?(env["REQUEST_METHOD"])

    logical, digest = Propshaft::Asset.extract_path_and_digest(path.delete_prefix(PREFIX))
    return unless digest

    current = Rails.application.assets.resolver.resolve(logical)
    current unless current.nil? || current == path
  end
end
