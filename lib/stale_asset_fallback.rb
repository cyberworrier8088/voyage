# frozen_string_literal: true

# During a rolling deploy, pages from one image ask for digests that only the other image has.
# Serving the current build of the same asset keeps the page styled. no-store stops browsers,
# Thruster and Cloudflare from caching that file, or a 404 for an asset only the other image has,
# under a URL that will soon serve something else.
class StaleAssetFallback
  PREFIX = "/assets/"

  def initialize(app)
    @app = app
  end

  def call(env)
    path = env["PATH_INFO"].to_s
    return @app.call(env) unless path.start_with?(PREFIX) && %w[GET HEAD].include?(env["REQUEST_METHOD"])

    current = current_path(path)
    status, headers, body = @app.call(current ? env.merge("PATH_INFO" => current) : env)
    headers["cache-control"] = "no-store" if status == 404 || (current && status == 200)
    [ status, headers, body ]
  end

  private

  def current_path(path)
    logical, digest = Propshaft::Asset.extract_path_and_digest(path.delete_prefix(PREFIX))
    return unless digest

    current = Rails.application.assets.resolver.resolve(logical)
    current unless current.nil? || current == path
  end
end
