# frozen_string_literal: true

module Fraud
  # Joe's YSWS API, scoped to one event. See JOE.md for the full surface; only
  # the half this app needs is here, which is creating a project and reading
  # back what happened to it.
  #
  # Outbound only. The decision comes back the other way as a webhook, not as
  # something this polls, so nothing here blocks on a review.
  class Client
    class Error < StandardError; end
    class NotConfigured < Error; end

    # Joe answers `{"message": "..."}` on every failure, which is the only
    # thing worth keeping off a refused request.
    class Refused < Error
      attr_reader :status

      def initialize(status, message, path)
        @status = status
        super("Joe refused #{path} with #{status}: #{message}")
      end
    end

    Created = Data.define(:id, :status, :existed) do
      # 200 means Joe already had this submission under the same
      # organizerPlatformId. Not an error: a reship is the same project.
      def existed? = existed
    end

    def self.configured? = Rails.application.config.fraud.api_key.present?

    def initialize(api_key: nil, event_id: nil, base_url: nil)
      config = Rails.application.config.fraud
      @api_key = api_key || config.api_key
      @event_id = event_id || config.event_id
      @base_url = base_url || config.base_url

      raise NotConfigured, "no fraud API key" if @api_key.blank?
      raise NotConfigured, "no fraud event id" if @event_id.blank?
    end

    # `submitter` is exactly one identifier, which is Joe's rule rather than a
    # preference: sending two is a 400.
    def create_project(name:, code_link:, submitter:, hackatime_projects: [],
                       demo_link: nil, organizer_platform_id: nil)
      body = {
        name: name,
        codeLink: code_link,
        demoLink: demo_link.presence,
        submitter: submitter,
        hackatimeProjects: Array(hackatime_projects),
        organizerPlatformId: organizer_platform_id
      }.compact

      response = call(:post, "#{event_path}/projects", body)
      Created.new(id: response.body["id"], status: response.body["status"],
                  existed: response.status == 200)
    end

    def projects = call(:get, "#{event_path}/projects").body["projects"]

    private

    def event_path = "/api/v1/ysws/events/#{ERB::Util.url_encode(@event_id)}"

    def call(verb, path, body = nil)
      response = connection.public_send(verb, path, body)
      parsed = response.body.is_a?(Hash) ? response.body : {}

      raise Refused.new(response.status, parsed["message"], path) unless response.success?

      response
    rescue Faraday::Error => e
      raise Error, "Joe request to #{path} failed: #{e.message}"
    end

    # No `raise_error`: the status is read above, so a 200 and a 201 can be
    # told apart and a refusal keeps the message that explains it.
    def connection
      @connection ||= Faraday.new(url: @base_url) do |f|
        f.request :json
        f.response :json
        f.headers["Authorization"] = "Bearer #{@api_key}"
        f.headers["Accept"] = "application/json"
        f.options.timeout = 10
        f.options.open_timeout = 5
      end
    end
  end
end
