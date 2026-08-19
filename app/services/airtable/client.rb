# frozen_string_literal: true

module Airtable
  # The whole of Voyage's Airtable surface: upserting records, and reading or
  # extending the base schema. Outbound only, and nothing here reads records
  # back, because Airtable is a copy of what this database already knows.
  class Client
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

    # `performUpsert` matches on a field rather than an Airtable record id, so
    # nothing here has to store one: the Voyage user id is the key. `typecast`
    # lets Airtable coerce a date string into a date column.
    def upsert(table:, records:, merge_on:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?
      raise Error, "at most #{BATCH_SIZE} records per write" if records.length > BATCH_SIZE

      patch("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}",
            performUpsert: { fieldsToMergeOn: [ merge_on ] },
            records: records.map { |fields| { fields: fields } },
            typecast: true)
    end

    # A row per call rather than an upsert on a key: the YSWS base keeps one
    # record per approval round, so a reship writes a new row beside the one
    # before it rather than overwriting it.
    def create(table:, fields:)
      raise NotConfigured, "no Airtable base id" if @base_id.blank?

      response = post("/v0/#{@base_id}/#{ERB::Util.url_encode(table)}",
                      records: [ { fields: fields } ], typecast: true)
      response.dig("records", 0, "id")
    end

    # --- Schema ------------------------------------------------------------

    # Every base the token can see. Only used when nothing has told us which
    # base to write to yet.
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

    def retry_after(response)
      header = response.headers["retry-after"]
      return DEFAULT_RETRY_AFTER if header.blank?

      header.to_i.clamp(1, 300)
    rescue StandardError
      DEFAULT_RETRY_AFTER
    end

    # No `raise_error`: the status is read above so a 429 and a 422 can be told
    # apart, and so a refusal keeps the body that explains it.
    def connection
      @connection ||= Faraday.new(url: @base_url) do |f|
        f.request :json
        f.response :json
        f.headers["Authorization"] = "Bearer #{@pat}"
        f.headers["Accept"] = "application/json"
        f.options.timeout = 10
        f.options.open_timeout = 5
      end
    end
  end
end
