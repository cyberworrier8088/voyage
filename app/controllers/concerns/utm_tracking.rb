# frozen_string_literal: true

module UtmTracking
  extend ActiveSupport::Concern

  SESSION_KEY = :utm
  PARAMS = %w[utm_source utm_medium utm_campaign utm_term utm_content].freeze
  # Keeps the cookie session well under its 4 KB limit.
  MAX_LENGTH = 100

  included do
    prepend_before_action :remember_utm_params
  end

  private

  # First touch wins: a later UTM link does not replace the one that brought the visitor in.
  def remember_utm_params
    return unless request.get? && session[SESSION_KEY].blank? && !signed_in?

    values = PARAMS.filter_map do |key|
      value = params[key]
      [ key, value.strip.first(MAX_LENGTH) ] if value.is_a?(String) && value.strip.present?
    end.to_h
    session[SESSION_KEY] = values if values.any?
  end

  def record_utm(user, values)
    return unless values.is_a?(Hash)

    values = values.slice(*PARAMS)
    user.update_columns(values) if values.any?
  end
end
