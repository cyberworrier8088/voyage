# frozen_string_literal: true

# Where `rate_limit` keeps its counters.
#
# Named rather than left to default to `Rails.cache`, because the default makes
# a limit that exists or does not depending on an unrelated setting: the test
# environment uses a null store, where every counter reads back as zero and no
# limit is ever reached. A limit nothing can exercise is a limit nobody will
# notice breaking.
#
# In test that is a fresh in-memory store, cleared between tests by
# ActiveSupport::TestCase. Everywhere else it is the application cache, so the
# count is shared by every Puma worker on the machine rather than counted
# separately in each. It is not shared *between* machines: two app servers means
# two counts, and every limit here is a ceiling on abuse rather than a quota
# anybody is entitled to spend exactly.
Rails.application.config.rate_limit_store =
  if Rails.env.test?
    ActiveSupport::Cache::MemoryStore.new
  else
    Rails.cache
  end
