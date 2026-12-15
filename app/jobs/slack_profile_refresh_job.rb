# frozen_string_literal: true

class SlackProfileRefreshJob < SlackApiJob
  discard_on ActiveRecord::RecordNotFound

  def perform(user_id:)
    user = User.find(user_id)
    Slack::Directory.refresh!(user) if Slack::Directory.due_a_refresh?(user)
  end
end
