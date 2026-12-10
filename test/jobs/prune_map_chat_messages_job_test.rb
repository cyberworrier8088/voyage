# frozen_string_literal: true

require "test_helper"

class PruneMapChatMessagesJobTest < ActiveSupport::TestCase
  test "deletes map chat older than 30 days and keeps the rest" do
    user = create_user
    log = ->(days_ago) { MapChatMessage.create!(user:, body: "#{days_ago}", started_at: days_ago.days.ago, ended_at: days_ago.days.ago) }
    log.call(31)
    log.call(29)

    PruneMapChatMessagesJob.perform_now

    assert_equal [ "29" ], MapChatMessage.pluck(:body)
  end
end
