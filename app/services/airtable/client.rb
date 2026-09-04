# frozen_string_literal: true

module Airtable
  # Record writes and reads plus schema read/extend. Reads exist only for the
  # second-pass review page, which shows the YSWS export row as Airtable holds
  # it; everything else treats Airtable as a copy of this database.
  class Client
    include HttpJsonClient
    class Error < StandardError; end

    # Airtable answers with a real status code and a body shaped
    # `{"error": {"type": ..., "message": ...}}`.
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

    # Airtable takes ten records per write and thirty seconds off the base after
    # a 429, which is the whole of its documented rate limiting.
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

    # --- Records -----------------------------------------------------------

    # `performUpsert` matches on `merge_on` field, not Airtable record id, so
    # we never need to store one.
    def upsert(table:, records:, merge_on:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?
      raise Error, "at most #{BATCH_SIZE} records per write" if records.length > BATCH_SIZE

      patch("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}",
            performUpsert: { fieldsToMergeOn: [ merge_on ] },
            records: records.map { |fields| { fields: fields } },
            typecast: true)
    end

    # Not an upsert: the YSWS base keeps one row per approval round, so a
    # reship adds a new row rather than overwriting the last one.
    def create(table:, fields:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      response = post("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}",
                      records: [ { fields: fields } ], typecast: true)
      response.dig("records", 0, "id")
    end

    # The full record: `{"id" => ..., "createdTime" => ..., "fields" => {...}}`.
    # A missing record surfaces as Refused with type NOT_FOUND.
    def record(table:, id:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      get("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}/#{id}")
    end

    def update_record(table:, id:, fields:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      patch("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}/#{id}",
            fields: fields, typecast: true)
    end

    # The tblXXX id, needed to build a record's web URL. Cached: a table's id
    # never changes.
    def table_id(name)
      Rails.cache.fetch("airtable/#{@base_id}/table_id/#{name}", expires_in: 1.week) do
        tables.find { |table| table["name"] == name }&.fetch("id")
      end
    end

    # --- Schema ------------------------------------------------------------

    # Used only before a base_id is configured.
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

    # The error member is a string for some failures and an object for others.
    def error_type(body)
      error = body["error"]
      error.is_a?(Hash) ? error["type"] : error
    end

    def retry_after(response) = super(response, default: DEFAULT_RETRY_AFTER)

    # No `raise_error`: the status is read above so a 429 and a 422 can be told
    # apart, and so a refusal keeps the body that explains it.
    def connection
      @connection ||= build_json_connection(url: @base_url, token: @pat)
    end
  end
end
