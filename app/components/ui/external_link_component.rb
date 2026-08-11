# frozen_string_literal: true

module Ui
  # A link to a URL a participant supplied. Two jobs:
  #
  #   - re-check the scheme at render time. Project validates the format on
  #     write, but a URL stored before that validation existed, or set from a
  #     console, would otherwise render as a live `javascript:` href.
  #   - carry rel="noopener noreferrer" every time, without four views having
  #     to remember.
  #
  # Renders the em-dash placeholder when there is no URL, so callers do not
  # need their own present? branch.
  class ExternalLinkComponent < BaseComponent
    SAFE_SCHEMES = %w[http https].freeze

    def initialize(url, label: "Open ↗", placeholder: "—")
      @url = url.to_s.strip
      @label = label
      @placeholder = placeholder
    end

    def call
      return tag.span(@placeholder, class: "text-parchment-500") unless safe?

      link_to(@label, @url, class: "text-brass-400 hover:text-brass-500",
                            rel: "noopener noreferrer", target: "_blank")
    end

    private

    def safe?
      return false if @url.blank?

      SAFE_SCHEMES.include?(URI.parse(@url).scheme&.downcase)
    rescue URI::InvalidURIError
      false
    end
  end
end
