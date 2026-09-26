# frozen_string_literal: true

module Circuits
  # Fills one member's row for one week from Hackatime: the seconds on each of their linked projects
  # between Monday 00:00 and Sunday 23:59 UTC. Runs on page reads, so it is throttled by the caller.
  class Refresh
    def self.call(...) = new(...).call

    def initialize(member, force: false)
      @member = member
      @week = member.circuit_week
      @user = member.user
      @force = force
    end

    # Only an open week is worth re-fetching; a closing week gets one last forced pass.
    def call
      return false unless @week.open? || @force
      return @member.touch_refreshed! unless @user.hackatime_connected? && @user.hackatime_user_id.present?

      rows = @user.projects.includes(:hackatime_links).filter_map do |project|
        names = project.hackatime_links.map(&:hackatime_project_name)
        next if names.empty?

        { "project_id" => project.id, "names" => names,
          "seconds" => seconds_for(names, from: @week.starts_at, to: @week.ends_at - 1.second) }
      end

      @member.record_hours!(rows, threshold: Setting.current.circuit_threshold_seconds)
      true
    rescue Hackatime::Client::Unauthorized
      @user.disconnect_hackatime!
      @member.touch_refreshed!
      false
    rescue Hackatime::Client::Error => e
      Rails.logger.info("[circuits] hours for #{@user.display_name} not refreshed: #{e.message}")
      @member.touch_refreshed!
      false
    end

    def seconds_for(names, from:, to:)
      total = client.stats_seconds(@user.hackatime_user_id, projects: names, start_date: from, end_date: to)
      raise Hackatime::Client::Error, "Hackatime answered without a total for #{names.join(', ')}" if total.nil?

      total
    end

    private

    def client = @client ||= Hackatime::Client.new(@user.hackatime_access_token)
  end
end
