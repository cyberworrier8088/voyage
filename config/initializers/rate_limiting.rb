# frozen_string_literal: true

# Explicit store, not the default Rails.cache: test env's default is a null store where every counter
# reads zero and no limit ever triggers.
Rails.application.config.rate_limit_store =
  if Rails.env.test?
    ActiveSupport::Cache::MemoryStore.new
  else
    Rails.cache
  end
