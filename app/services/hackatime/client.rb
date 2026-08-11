# frozen_string_literal: true

module Hackatime
  # Thin wrapper over the Hackatime REST API, scoped to one user's access
  # token. Endpoints and parameter names are documented in RESEARCH.md §3.
  #
  # Every method here is date-window aware. Hackatime's project list reports
  # lifetime totals by default, and lifetime totals are exactly what a YSWS
  # program must not pay out on, so `start_date` is threaded through
  # everywhere and the result is labelled with whether the window could be
  # confirmed.
  class Client
    class Error < StandardError; end
    class Unauthorized < Error; end

    Project = Data.define(:name, :total_seconds, :languages, :archived) do
      def hours = (total_seconds / 3600.0).round(1)
    end

    def initialize(access_token, base_url: nil)
      raise Unauthorized, "no Hackatime access token" if access_token.blank?

      @access_token = access_token
      @base_url = base_url || Rails.application.config.hackatime.base_url
    end

    def me
      get("/api/v1/authenticated/me")
    end

    # Projects, scoped to `start_date` when one is given.
    #
    # The public docs do not state whether this endpoint honours `start_date`
    # (RESEARCH.md flags this as the one unverified contract). We send it
    # anyway and cross-check the result against /hours, which definitely does
    # honour it — see `#windowed`.
    def projects(start_date: nil, include_archived: false)
      params = { include_archived: include_archived }
      params[:start_date] = start_date.to_date.iso8601 if start_date.present?

      body = get("/api/v1/authenticated/projects", params)
      Array(extract_projects(body)).map do |p|
        p = p.with_indifferent_access
        Project.new(
          name: p[:name].to_s,
          total_seconds: p[:total_seconds].to_i,
          languages: Array(p[:languages]).map(&:to_s),
          archived: ActiveModel::Type::Boolean.new.cast(p[:archived]) || false
        )
      end
    end

    # Account-wide seconds in a window. This endpoint's `start_date`/`end_date`
    # params are documented, so its answer is trustworthy.
    def total_seconds(start_date: nil, end_date: nil)
      params = {}
      params[:start_date] = start_date.to_date.iso8601 if start_date.present?
      params[:end_date] = end_date.to_date.iso8601 if end_date.present?

      get("/api/v1/authenticated/hours", params).with_indifferent_access[:total_seconds].to_i
    end

    # Projects plus the corroborating account-wide total, so a caller can see
    # whether the per-project numbers actually respected the window.
    #
    # If the sum of per-project seconds materially exceeds the account-wide
    # windowed total, the project endpoint ignored `start_date` and we are
    # looking at lifetime numbers. `consistent` false means "show these as
    # unverified" — it does not mean "hide them".
    def windowed(start_date: nil)
      projects = projects(start_date: start_date)
      account_total = total_seconds(start_date: start_date)
      project_sum = projects.sum(&:total_seconds)

      # 5% slack absorbs ordinary drift between two non-atomic reads.
      consistent = start_date.blank? || account_total.zero? ||
                   project_sum <= (account_total * 1.05).ceil

      { projects: projects, account_seconds: account_total,
        project_seconds: project_sum, consistent: consistent }
    end

    private

    # The API has used both a bare array and a { projects: [...] } envelope
    # across versions. Accept either rather than breaking on a reshape.
    def extract_projects(body)
      case body
      when Array then body
      when Hash  then body["projects"] || body["data"] || []
      else []
      end
    end

    def get(path, params = {})
      response = connection.get(path, params.compact)
      response.body
    rescue Faraday::UnauthorizedError, Faraday::ForbiddenError => e
      raise Unauthorized, "Hackatime rejected the token (#{e.response&.dig(:status)})"
    rescue Faraday::Error => e
      raise Error, "Hackatime request to #{path} failed: #{e.message}"
    end

    def connection
      @connection ||= Faraday.new(url: @base_url) do |f|
        f.request :json
        f.response :json
        f.response :raise_error
        f.headers["Authorization"] = "Bearer #{@access_token}"
        f.headers["Accept"] = "application/json"
        f.options.timeout = 10
        f.options.open_timeout = 5
      end
    end
  end
end
