# frozen_string_literal: true

module Hackatime
  # The Hackatime REST API, scoped to one user's token. Endpoints and
  # parameter names are in RESEARCH.md §3.
  #
  # Every method is date-window aware: the project list reports lifetime totals
  # by default, which is exactly what a YSWS program must not pay out on.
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

    # The docs do not say whether this endpoint honours `start_date`
    # (RESEARCH.md flags it as the one unverified contract), so it is sent
    # anyway and cross-checked against /hours in `#windowed`.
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

    # This endpoint's window params are documented, so its answer is trusted.
    def total_seconds(start_date: nil, end_date: nil)
      params = {}
      params[:start_date] = start_date.to_date.iso8601 if start_date.present?
      params[:end_date] = end_date.to_date.iso8601 if end_date.present?

      get("/api/v1/authenticated/hours", params).with_indifferent_access[:total_seconds].to_i
    end

    # If the per-project seconds materially exceed the account-wide windowed
    # total, the project endpoint ignored `start_date` and these are lifetime
    # numbers. `consistent` false means show them as unverified, not hide them.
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

    # The API has used both a bare array and a { projects: [...] } envelope.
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
