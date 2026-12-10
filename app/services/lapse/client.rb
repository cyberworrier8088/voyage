# frozen_string_literal: true

module Lapse
  # Read-only. The user's own token, when they have connected Lapse, lets unlisted timelapses
  # through; without one only public ones come back.
  class Client
    include HttpJsonClient
    class Error < StandardError
      attr_reader :code

      def initialize(message = nil, code: nil)
        super(message)
        @code = code
      end

      def not_found? = code == "NOT_FOUND"
    end

    MY_TIMELAPSES_PAGE = 100
    MY_TIMELAPSES_MAX_PAGES = 5

    Timelapse = Data.define(:id, :name, :created_at, :visibility, :hackatime_project,
                            :playback_url, :thumbnail_url, :duration) do
      def self.url_for(id) = "#{Rails.application.config.lapse.site_url}/timelapse/#{id}"

      def url = self.class.url_for(id)

      def processing? = playback_url.blank?

      def public? = visibility == "PUBLIC"
    end

    def initialize(access_token: nil, base_url: nil)
      @access_token = access_token
      @base_url = base_url || Rails.application.config.lapse.base_url
    end

    def timelapses_for_project(hackatime_user_id:, project_key:)
      body = get("/api/hackatime/timelapsesForProject",
                 hackatimeUserId: hackatime_user_id.to_s, projectKey: project_key.to_s)
      Array(body.dig("data", "timelapses")).map { |row| build(row) }
    end

    # Needs the user's own token. Newest first.
    def my_timelapses
      cursor = nil
      MY_TIMELAPSES_MAX_PAGES.times.flat_map do
        next [] if cursor == :done

        body = get("/api/timelapse/myPublishedTimelapses", { limit: MY_TIMELAPSES_PAGE, cursor: cursor }.compact)
        cursor = body.dig("data", "nextCursor").presence || :done
        Array(body.dig("data", "timelapses")).map { |row| build(row) }
      end
    end

    def timelapse(id)
      build(get("/api/timelapse/query", id: id.to_s).dig("data", "timelapse") || {})
    end

    private

    def build(row)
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

    def get(path, params = {})
      response = connection.get(path, params)
      body = response.body
      unless body.is_a?(Hash)
        raise Error.new("Lapse answered #{response.status}", code: ("NOT_FOUND" if response.status == 404))
      end
      unless body["ok"] && response.success?
        raise Error.new(body["message"].presence || body["error"].to_s.presence || "Lapse answered #{response.status}",
                        code: body["error"].presence || ("NOT_FOUND" if response.status == 404))
      end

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
