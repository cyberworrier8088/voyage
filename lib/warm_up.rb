# frozen_string_literal: true

# Renders the public pages several times after boot. In production each route stays slow for its
# first 8-20 requests, so without this a pod's first visitors pay for it.
module WarmUp
  HITS = 10
  # /up answers 503 until this ends; one slow request can overrun it, and orchard's liveness check
  # restarts the pod after 3 failures 30s apart.
  TIMEOUT = 30
  USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0 Safari/537.36"

  class << self
    def ready? = @ready.nil? || @ready.true?

    def start(app = Rails.application)
      @ready = Concurrent::AtomicBoolean.new(false)
      Thread.new { run(app) }
    end

    def run(app)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TIMEOUT
      targets = Rails.application.executor.wrap { paths }
      Rails.logger.silence do
        HITS.times do
          targets.each do |path|
            return if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

            get(app, path)
          end
        end
      end
    rescue StandardError => e
      Rails.error.report(e, handled: true)
    ensure
      @ready&.make_true
    end

    def paths
      username = User.publicly_visible.order(:id).pick(:username)
      [ "/", "/home", "/feed", "/shop", ("/u/#{username}" if username) ].compact
    end

    private

    def get(app, path)
      url = "#{base_url}#{path}"
      # MockRequest sets SERVER_NAME but no Host header, which production's host authorization rejects.
      env = Rack::MockRequest.env_for(url, "HTTP_HOST" => URI.parse(url).authority, "HTTP_ACCEPT" => "text/html",
                                           "HTTP_USER_AGENT" => USER_AGENT)
      _status, _headers, body = app.call(env)
      body.close if body.respond_to?(:close)
    end

    def base_url
      uri = URI.parse(ENV.fetch("APP_URL", "http://localhost"))
      "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"
    end
  end
end
