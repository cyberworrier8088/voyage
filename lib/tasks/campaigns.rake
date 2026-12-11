# frozen_string_literal: true

namespace :campaigns do
  desc "Count media devlogs that members posted on their current devlog step before devlogs counted on posting"
  task backfill_media_devlogs: :environment do
    puts "counted #{Campaigns::MediaDevlogBackfill.call} devlogs"
  end
end
