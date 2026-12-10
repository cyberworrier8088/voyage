# frozen_string_literal: true

module UtmTracking
  extend ActiveSupport::Concern

  SESSION_KEY = :utm
  PARAMS = %w[utm_source utm_medium utm_campaign utm_term utm_content].freeze
  # The session cookie holds these and has a 4 KB limit; its JSON escapes characters like < to six bytes.
  MAX_LENGTH = 100
  DISALLOWED = /[^\w.\-+ ]/

  included do
    prepend_before_action :remember_utm_params
  end

  private

  # First touch wins: a later UTM link does not replace the one that brought the visitor in.
  def remember_utm_params
    return unless request.get? && session[SESSION_KEY].blank? && !signed_in?

    values = PARAMS.filter_map do |key|
      value = params[key]
      next unless value.is_a?(String)

      value = value.scrub("").gsub(DISALLOWED, "").squish.first(MAX_LENGTH)
      [ key, value ] if value.present?
    end.to_h
    session[SESSION_KEY] = values if values.any?
  end

  def record_utm(user, values)
    return unless values.is_a?(Hash)

    values = values.slice(*PARAMS)
    user.update_columns(values) if values.any?
  end
end
