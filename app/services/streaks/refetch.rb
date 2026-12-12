# frozen_string_literal: true

module Streaks
  # One-off: rewrites recent days that were recorded from total Hackatime time with time on linked projects only.
  class Refetch
    def self.call(...) = new(...).call

    def initialize(user, days:)
      @user = user
      @days = days
    end

    def call
      return false unless @user.hackatime_connected? && @user.hackatime_user_id.present?

      rows = @user.activity_days.where(on: (@user.today - @days + 1)..@user.today).where.not(source: :frozen).to_a
      names = Backfill.project_names(@user)
      seconds = rows.to_h { |day| [ day.on, names.empty? ? 0 : fetch(names, day.on) ] }

      ActivityDay.transaction do
        rows.each { |day| day.update!(seconds: seconds.fetch(day.on)) }
      end
      Recount.call(@user)
      true
    rescue Hackatime::Client::Unauthorized
      @user.disconnect_hackatime!
      false
    rescue Hackatime::Client::Error => e
      Rails.logger.warn("[streaks] refetch failed for user #{@user.id}: #{e.message}")
      false
    end

    private

    def fetch(names, date)
      total = client.stats_seconds(@user.hackatime_user_id, projects: names, start_date: date, end_date: date)
      raise Hackatime::Client::Error, "Hackatime answered without a total for #{date}" if total.nil?

      total
    end

    def client = @client ||= Hackatime::Client.new(@user.hackatime_access_token)
  end
end
