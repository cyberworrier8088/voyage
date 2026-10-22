# frozen_string_literal: true

# A revoked or expired user token is dropped so the maker stops offering the push until Slack is reconnected.
class SlackPhotoJob < SlackApiJob
  EXPIRED = %w[token_revoked token_expired invalid_auth not_authed account_inactive].freeze

  discard_on ActiveRecord::RecordNotFound

  def perform(user_id:)
    user = User.find(user_id)
    return unless user.slack_photo_connected? && user.custom_avatar?

    Slack::Client.new(token: user.slack_user_token).set_photo(Avatar.compose(user.avatar_parts, branded: true))
  rescue Slack::Client::Refused => e
    raise unless EXPIRED.include?(e.code)

    Rails.logger.warn("[slack] photo token for user #{user_id} no longer works: #{e.code}")
    user.disconnect_slack_photo!
  end
end
