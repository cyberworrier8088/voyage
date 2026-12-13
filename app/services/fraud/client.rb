# frozen_string_literal: true

module Fraud
  # Telescreen's Primary Reviews API. The key belongs to one event, so no path names it.
  class Client
    include HttpJsonClient
    class Error < StandardError; end
    class NotConfigured < Error; end

    class Refused < Error
      attr_reader :status

      def initialize(status, message, path)
        @status = status
        super("Telescreen refused #{path} with #{status}: #{message}")
      end
    end

    PROJECTS_PATH = "/api/v1/ysws/projects"

    def self.configured? = Rails.application.config.fraud.api_key.present?

    def initialize(api_key: nil, base_url: nil)
      config = Rails.application.config.fraud
      @api_key = api_key || config.api_key
      @base_url = base_url || config.base_url

      raise NotConfigured, "no fraud API key" if @api_key.blank?
    end

    def create_project(name:, code_url:, submitter:, hackatime_projects:,
                       demo_url: nil, external_id: nil, window: nil)
      body = {
        name: name,
        kind: "hackatime",
        codeUrl: code_url,
        demoUrl: demo_url.presence,
        submitter: submitter,
        hackatimeProjects: Array(hackatime_projects),
        window: window,
        externalId: external_id
      }.compact

      call(:post, PROJECTS_PATH, body).body["id"]
    end

    # Telescreen refuses with 409 once a fraud reviewer has claimed or scored the project.
    def delete_project(id, signed_off_by:)
      call(:delete, "#{PROJECTS_PATH}/#{ERB::Util.url_encode(id)}", { signedOffBy: signed_off_by })
      true
    end

    private

    def call(verb, path, body = nil)
      # Faraday's #delete sends its second argument as query params, so the body goes through run_request.
      response = connection.run_request(verb, path, body, nil)
      parsed = response.body.is_a?(Hash) ? response.body : {}

      raise Refused.new(response.status, parsed["message"], path) unless response.success?

      response
    rescue Faraday::Error => e
      raise Error, "Telescreen request to #{path} failed: #{e.message}"
    end

    def connection
      @connection ||= build_json_connection(url: @base_url, token: @api_key)
    end
  end
end
