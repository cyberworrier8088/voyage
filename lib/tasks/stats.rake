# frozen_string_literal: true

namespace :stats do
  desc "Fill visit_days from past activity so retention covers the time before visits were recorded"
  task backfill_visit_days: :environment do
    puts "inserted #{VisitDay.backfill!} visit days"
  end
end
