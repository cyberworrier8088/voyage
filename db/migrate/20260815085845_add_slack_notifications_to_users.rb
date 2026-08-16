# frozen_string_literal: true

# What the bot needs to know about a participant: whether they want DMs, which
# kinds, and when we last managed to look them up in the workspace.
#
# `slack_id` and `time_zone` already exist. The bot fills both (see
# Slack::Directory), so nothing here duplicates them.
class AddSlackNotificationsToUsers < ActiveRecord::Migration[8.1]
  def change
    # The global off. Default on, because the whole point of the bot is that a
    # DM lands and an email does not, and a program nobody hears from is a
    # program nobody finishes. Turning it off is one checkbox in the account
    # panel.
    add_column :users, :slack_dms, :boolean, default: true, null: false

    # The per-category opt-outs, as a list of Notice keys. A JSON column and
    # not a join table: there are six categories, the list is only ever read
    # whole, and nobody will ever query "who muted streaks".
    add_column :users, :muted_notices, :json, default: [], null: false

    # When the workspace lookup last ran, successful or not. This is what makes
    # the refresh lazy rather than a cron: a user with no Slack id and a recent
    # attempt is left alone, so somebody who simply is not in the workspace is
    # not looked up on every single notification.
    add_column :users, :slack_checked_at, :datetime
  end
end
