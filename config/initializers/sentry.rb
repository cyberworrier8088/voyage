Sentry.init do |config|
  config.dsn = ENV["SENTRY_DSN"]
  config.enabled_environments = %w[production]
  config.breadcrumbs_logger = [ :active_support_logger, :http_logger ]
  config.send_default_pii = true

  config.enabled_patches << :logger

  # Defaults are 1s open and 2s read; the jobs pod hits the 1s connect timeout on a flaky egress path.
  # The default is half the detected CPUs, which is 0 in the production pods and makes every send block its request.
  config.background_worker_threads = 2
  config.transport.open_timeout = 5
  config.transport.timeout = 5

  config.traces_sampler = lambda do |context|
    path = context.dig(:env, "PATH_INFO").to_s
    path.start_with?("/up", "/cable") ? 0.0 : (ENV["SENTRY_TRACES_SAMPLE_RATE"].presence || 0.05).to_f
  end
  # Relative to sampled traces.
  config.profiles_sample_rate = (ENV["SENTRY_PROFILES_SAMPLE_RATE"].presence || 0.1).to_f
end
