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
      waits = 0
      begin
        found += 1 if Slack::Directory.refresh!(user)
      rescue Slack::Client::RateLimited => e
        raise if (waits += 1) > 3

        sleep e.retry_after.to_i.clamp(1, 300)
        retry
      end
    rescue Slack::Client::Unavailable => e
      warn "skipped user #{user.id}: #{e.message}"
    end

    puts "asked Slack about #{asked} of #{scope.count}, matched #{found}"
  end

  desc "Invite every member with a Slack id to the channels in SLACK_JOIN_CHANNEL_IDS"
  task invite_to_join_channels: :environment do
    abort "No Slack token. Set SLACK_BOT_TOKEN or credentials `slack.bot_token`." unless Slack::Client.configured?
    abort "SLACK_JOIN_CHANNEL_IDS is empty." if Rails.application.config.slack.join_channel_ids.empty?

    queued = 0
    User.where.not(slack_id: [ nil, "" ]).find_each do |user|
      SlackChannelJoinJob.set(wait: SlackChannelJoinJob::BACKFILL_SPACING * queued).perform_later(user_id: user.id)
      queued += 1
    end

    puts "queued invites for #{queued} members"
  end
end
