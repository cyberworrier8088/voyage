# frozen_string_literal: true

class PruneMapChatMessagesJob < ApplicationJob
  queue_as :default

  KEEP_FOR = 30.days

  def perform
    MapChatMessage.where(ended_at: ...KEEP_FOR.ago).delete_all
  end
end
