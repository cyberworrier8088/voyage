# frozen_string_literal: true

class HackatimeTrustCheckJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(user_id)
    user = User.find(user_id)
    return unless user.hackatime_connected?

    user.record_hackatime_trust!(Hackatime::Client.new(user.hackatime_access_token).trust_level)
  rescue Hackatime::Client::Error => e
    Rails.logger.info("[hackatime] trust check for user #{user_id} failed: #{e.message}")
  end
end
