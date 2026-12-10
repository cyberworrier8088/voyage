# frozen_string_literal: true

class RefreshDevlogTimelapsesJob < ApplicationJob
  def perform
    client = Lapse::Client.new
    DevlogTimelapse.find_each do |timelapse|
      timelapse.refresh!(client)
    rescue Lapse::Client::Error => e
      Rails.logger.warn("[lapse] couldn't refresh timelapse #{timelapse.lapse_id}: #{e.message}")
    end
  end
end
