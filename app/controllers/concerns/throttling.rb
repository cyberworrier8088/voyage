# frozen_string_literal: true

# `rate_limit`, counting in the store this app keeps its counters in.
#
# A thin wrapper for one reason: the store has to be passed every time, because
# the default is `Rails.cache` and in test that is a null store where no limit
# is ever reached. A limit nobody can test is a limit that quietly stops
# working. See config/initializers/rate_limiting.rb.
module Throttling
  extend ActiveSupport::Concern

  class_methods do
    def throttle(**options, &block)
      rate_limit(store: Rails.application.config.rate_limit_store, **options, &block)
    end
  end
end
