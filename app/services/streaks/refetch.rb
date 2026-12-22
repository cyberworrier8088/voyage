# frozen_string_literal: true

module Streaks
  # Replaces recent days with Hackatime's current time on linked projects, even when that is lower.
  class Refetch
    def self.call(...) = new(...).call

    # `keep_qualified` never takes a day that met the streak minimum below it.
    def initialize(user, days:, keep_qualified: false)
      @user = user
      @days = days
      @keep_qualified = keep_qualified
    end

    def call
      return false unless @user.hackatime_connected? && @user.hackatime_user_id.present?

      # No upper bound: moving west leaves a row dated after the member's new today.
      rows = @user.activity_days.where(on: (@user.today - @days + 1)..).where.not(source: :frozen).to_a
      names = Backfill.project_names(@user)
      seconds = rows.to_h { |day| [ day.on, seconds_for(day, names) ] }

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

    def seconds_for(day, names)
      return 0 if names.empty? || day.on > @user.today

      seconds = Backfill.day_seconds(client, @user, names, day.on)
      return seconds unless @keep_qualified && day.qualified?

      [ seconds, Setting.current.streak_threshold_seconds ].max
    end

    def client = @client ||= Hackatime::Client.new(@user.hackatime_access_token)
  end
end
