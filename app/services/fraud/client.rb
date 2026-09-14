# frozen_string_literal: true

module Fraud
  class Client
    include HttpJsonClient
    class Error < StandardError; end
    class NotConfigured < Error; end

    class Refused < Error
      attr_reader :status

      def initialize(status, message, path)
        @status = status
        super("Joe refused #{path} with #{status}: #{message}")
      end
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

    # `submitter` is exactly one identifier, which is Joe's rule rather than a preference: sending two is a 400.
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

      call(:post, "#{event_path}/projects", body).body["id"]
    end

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

    def connection
      @connection ||= build_json_connection(url: @base_url, token: @api_key)
    end
  end
end
