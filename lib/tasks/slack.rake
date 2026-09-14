# frozen_string_literal: true

# `Slack::Directory.refresh!` stamps `slack_checked_at` whether or not it finds anybody, so a participant
# who is not in the workspace costs one request per run rather than one per event.
namespace :slack do
  desc "Look up the Slack id for accounts that have an email and no id yet"
  task backfill: :environment do
    unless Slack::Client.configured?
      abort "No Slack token. Set SLACK_BOT_TOKEN or credentials `slack.bot_token`."
    end

    scope = User.where(slack_id: nil).where.not(email: [ nil, "" ])
    found = 0
    asked = 0

    scope.find_each do |user|
      next unless Slack::Directory.due_a_lookup?(user)

      asked += 1
      found += 1 if Slack::Directory.refresh!(user)
    end

    puts "asked Slack about #{asked} of #{scope.count}, matched #{found}"
  end
end
