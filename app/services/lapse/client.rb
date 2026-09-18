# frozen_string_literal: true

module Lapse
  # Read-only. The user's own token, when they have connected Lapse, lets unlisted timelapses
  # through; without one only public ones come back.
  class Client
    include HttpJsonClient
    class Error < StandardError; end

    Timelapse = Data.define(:id, :name, :created_at, :visibility, :hackatime_project,
                            :playback_url, :thumbnail_url, :duration) do
      def url = "#{Rails.application.config.lapse.site_url}/timelapse/#{id}"

      def processing? = playback_url.blank?
    end

    def initialize(access_token: nil, base_url: nil)
      @access_token = access_token
      @base_url = base_url || Rails.application.config.lapse.base_url
    end

    def timelapses_for_project(hackatime_user_id:, project_key:)
      body = get("/api/hackatime/timelapsesForProject",
                 hackatimeUserId: hackatime_user_id.to_s, projectKey: project_key.to_s)
      Array(body.dig("data", "timelapses")).map do |row|
        row = row.with_indifferent_access
        Timelapse.new(
          id: row[:id].to_s,
          name: row[:name].to_s,
          created_at: Time.zone.at(row[:createdAt].to_f / 1000),
          visibility: row[:visibility].to_s,
          hackatime_project: row.dig(:private, :hackatimeProject),
          playback_url: row[:playbackUrl].presence,
          thumbnail_url: row[:thumbnailUrl].presence,
          duration: row[:duration].to_f
        )
      end
    end

    private

    def get(path, params = {})
      response = connection.get(path, params)
      body = response.body
      raise Error, "Lapse answered #{response.status}" unless response.success? && body.is_a?(Hash)
      raise Error, body["message"].presence || body["error"].to_s unless body["ok"]

      body
    rescue Faraday::Error => e
      raise Error, e.message
    end

    def connection
      @connection ||= build_json_connection(url: @base_url, token: @access_token).tap do |f|
        f.headers.delete("Authorization") if @access_token.blank?
      end
    end
  end
end
