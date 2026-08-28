# frozen_string_literal: true

# Explicit store for `rate_limit`, not the default `Rails.cache` — test env's
# default is a null store where every counter reads zero and no limit ever
# triggers. In-memory here (cleared between tests); the app cache elsewhere,
# shared across Puma workers on one machine but not across machines — these
# limits are a ceiling on abuse, not an exact per-user quota.
Rails.application.config.rate_limit_store =
  if Rails.env.test?
    ActiveSupport::Cache::MemoryStore.new
  else
    Rails.cache
  end
