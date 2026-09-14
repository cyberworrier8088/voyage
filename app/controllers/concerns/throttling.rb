# frozen_string_literal: true

# `rate_limit`'s default store is `Rails.cache`, which is a null store in test, so limits would never trigger.
module Throttling
  extend ActiveSupport::Concern

  class_methods do
    def throttle(**options, &block)
      rate_limit(store: Rails.application.config.rate_limit_store, **options, &block)
    end
  end
end
