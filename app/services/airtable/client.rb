# frozen_string_literal: true

module Airtable
  class Client
    include HttpJsonClient
    class Error < StandardError; end

    class Refused < Error
      attr_reader :type

      def initialize(type, path)
        @type = type.to_s
        super("Airtable refused #{path}: #{@type}")
      end
    end

    class RateLimited < Error
      attr_reader :retry_after

      def initialize(retry_after)
        @retry_after = retry_after
        super("Airtable rate limited, retry after #{retry_after}s")
      end
    end

    class NotConfigured < Error; end

    # Ten records per write and thirty seconds off the base after a 429: the whole of Airtable's rate limiting.
    BATCH_SIZE = 10
    DEFAULT_RETRY_AFTER = 30

    def self.configured?
      Rails.application.config.airtable.pat.present? &&
        Rails.application.config.airtable.base_id.present?
    end

    def initialize(pat: nil, base_id: nil, base_url: nil)
      config = Rails.application.config.airtable
      @pat = pat || config.pat
      @base_id = base_id || config.base_id
      @base_url = base_url || config.base_url

      raise NotConfigured, "no Airtable personal access token" if @pat.blank?
    end

    def upsert(table:, records:, merge_on:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?
      raise Error, "at most #{BATCH_SIZE} records per write" if records.length > BATCH_SIZE

      patch("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}",
            performUpsert: { fieldsToMergeOn: [ merge_on ] },
            records: records.map { |fields| { fields: fields } },
            typecast: true)
    end

    # Not an upsert: the YSWS base keeps one row per approval round, so a reship adds a row, not overwrites one.
    def create(table:, fields:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      response = post("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}",
                      records: [ { fields: fields } ], typecast: true)
      response.dig("records", 0, "id")
    end

    def record(table:, id:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      get("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}/#{id}")
    end

    def update_record(table:, id:, fields:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      patch("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}/#{id}",
            fields: fields, typecast: true)
    end

    # A record that is already gone counts as deleted.
    def delete_record(table:, id:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      call(:delete, "/v0/#{@base_id}/#{ERB::Util.url_encode(table)}/#{id}")
    rescue Refused => e
      raise unless e.type.in?(%w[NOT_FOUND MODEL_ID_NOT_FOUND])

      { "deleted" => true, "id" => id }
    end

    def table_id(name)
      Rails.cache.fetch("airtable/#{@base_id}/table_id/#{name}", expires_in: 1.week) do
        tables.find { |table| table["name"] == name }&.fetch("id")
      end
    end

    def bases = get("/v0/meta/bases")["bases"]

    def tables
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      get("/v0/meta/bases/#{@base_id}/tables")["tables"]
    end

    def create_table(name:, fields:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      post("/v0/meta/bases/#{@base_id}/tables", name: name, fields: fields)
    end

    def create_field(table_id:, field:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      post("/v0/meta/bases/#{@base_id}/tables/#{table_id}/fields", **field)
    end

    private

    def get(path) = call(:get, path)

    def post(path, **body) = call(:post, path, body)

    def patch(path, **body) = call(:patch, path, body)

    def call(verb, path, body = nil)
      response = connection.public_send(verb, path, body)

      raise RateLimited, retry_after(response) if response.status == 429

      parsed = response.body
      unless parsed.is_a?(Hash)
        raise Error, "Airtable returned #{parsed.class} from #{path}, expected an object"
      end

      raise Refused.new(error_type(parsed), path) unless response.success?

      parsed
    rescue Faraday::Error => e
      raise Error, "Airtable request to #{path} failed: #{e.message}"
    end

    def error_type(body)
      error = body["error"]
      error.is_a?(Hash) ? error["type"] : error
    end

    def retry_after(response) = super(response, default: DEFAULT_RETRY_AFTER)

    def connection
      @connection ||= build_json_connection(url: @base_url, token: @pat)
    end
  end
end
