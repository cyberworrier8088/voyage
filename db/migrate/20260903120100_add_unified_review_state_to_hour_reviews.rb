# frozen_string_literal: true

# Local mirrors of second-pass state Voyage itself writes (the Unified DB
# checkbox is only ever ticked from Voyage), so the review panel's tabs need
# no Airtable calls.
class AddUnifiedReviewStateToHourReviews < ActiveRecord::Migration[8.1]
  def change
    add_column :hour_reviews, :unified_submitted_at, :datetime
    add_column :hour_reviews, :unified_submitted_by_id, :bigint
    add_column :hour_reviews, :reverted_at, :datetime
    add_column :hour_reviews, :reverted_by_id, :bigint

    add_index :project_events, [ :actor_id, :kind ]
  end
end
