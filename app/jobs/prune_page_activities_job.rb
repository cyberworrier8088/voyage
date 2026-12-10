# frozen_string_literal: true

class PrunePageActivitiesJob < ApplicationJob
  def perform
    PageActivity.where(bucket_at: ...PageActivity::KEEP_FOR.ago).in_batches(of: 10_000).delete_all
  end
end
