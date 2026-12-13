# frozen_string_literal: true

namespace :reviewer_pay do
  desc "Price every past review decision that has no payout yet"
  task backfill: :environment do
    before = ReviewPayout.count
    ReviewPayout.backfill!
    puts "Created #{ReviewPayout.count - before} review payouts."
  end
end
