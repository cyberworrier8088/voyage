# frozen_string_literal: true

# The one Faraday shape every outbound API speaks: JSON in, JSON out, a bearer
# token, and timeouts that mean it. Each client (Slack, Airtable, Hackatime,
# Joe) keeps its own error taxonomy and its own decision about
# `raise_on_status` — Slack answers 200 for failures, Hackatime wants the
# status raised so Unauthorized can be told apart — but the wiring is shared,
# so a fix to one concern (a retry budget, instrumentation) lands everywhere.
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

  # Same clamp twice over, same reason: a missing or absurd Retry-After must
  # not turn into an immediate hammer or a month-long sleep.
  def retry_after(response, default:)
    header = response.headers["retry-after"]
    return default if header.blank?

    header.to_i.clamp(1, 300)
  rescue StandardError
    default
  end
end
