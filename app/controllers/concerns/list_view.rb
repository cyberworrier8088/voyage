# frozen_string_literal: true

module ListView
  extend ActiveSupport::Concern

  VIEWS = %w[list gallery].freeze

  included do
    before_action :remember_list_view
    helper_method :list_view
  end

  def list_view(default = "list")
    params[:view].presence_in(VIEWS) || cookies[list_view_cookie].presence_in(VIEWS) || default
  end

  private

  def list_view_cookie = :list_view

  def remember_list_view
    return unless params[:view].present?

    cookies[list_view_cookie] = { value: params[:view].presence_in(VIEWS), expires: 1.year } if params[:view].in?(VIEWS)
  end
end
