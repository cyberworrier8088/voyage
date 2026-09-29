# frozen_string_literal: true

module Ui
  class ExternalLinkComponent < BaseComponent
    SAFE_SCHEMES = %w[http https].freeze

    def self.safe_url?(url)
      url = url.to_s.strip
      return false if url.blank?

      SAFE_SCHEMES.include?(URI.parse(url).scheme&.downcase)
    rescue URI::InvalidURIError
      false
    end

    def initialize(url, label: "Open ↗", placeholder: "—")
      @url = url.to_s.strip
      @label = label
      @placeholder = placeholder
    end

    def call
      return tag.span(@placeholder, class: "text-ink-500") unless safe?

      link_to(@label, @url, class: "link", rel: "noopener noreferrer", target: "_blank")
    end

    private

    def safe? = self.class.safe_url?(@url)
  end
end
