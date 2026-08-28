# frozen_string_literal: true

# Shared Faraday wiring for outbound API clients (Slack, Airtable, Hackatime,
# Joe): JSON, bearer token, timeouts. Each client picks its own
# `raise_on_status` (Slack returns 200 on failure; Hackatime needs the status
# raised to distinguish Unauthorized).
module HttpJsonClient
  TIMEOUT = 10
  OPEN_TIMEOUT = 5

  def build_json_connection(url:, token:, raise_on_status: false)
    Faraday.new(url: url) do |f|
      f.request :json
      f.response :json
      f.response :raise_error if raise_on_status
      f.headers["Authorization"] = "Bearer #{token}"
      f.headers["Accept"] = "application/json"
      f.options.timeout = TIMEOUT
      f.options.open_timeout = OPEN_TIMEOUT
    end
  end

  # Clamps a missing or absurd Retry-After to a sane range.
  def retry_after(response, default:)
    header = response.headers["retry-after"]
    return default if header.blank?

    header.to_i.clamp(1, 300)
  rescue StandardError
    default
  end
end
