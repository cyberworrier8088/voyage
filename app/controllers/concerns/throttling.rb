# frozen_string_literal: true

# Wraps `rate_limit` to always pass an explicit store — `rate_limit`'s
# default is `Rails.cache`, which is a null store in test, so limits would
# never trigger there. See config/initializers/rate_limiting.rb.
module Throttling
  extend ActiveSupport::Concern

  class_methods do
    def throttle(**options, &block)
      rate_limit(store: Rails.application.config.rate_limit_store, **options, &block)
    end
  end
end
