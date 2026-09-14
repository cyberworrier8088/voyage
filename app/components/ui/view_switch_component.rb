# frozen_string_literal: true

module Ui
  class ViewSwitchComponent < BaseComponent
    VIEWS = { "list" => { icon: :list, label: "List" }, "gallery" => { icon: :grid, label: "Gallery" } }.freeze

    def initialize(current:, **options)
      @current = VIEWS.key?(current) ? current : "list"
      @options = options
    end

    private

    def url_for_view(view)
      "#{request.path}?#{request.query_parameters.except("page").merge("view" => view).to_query}"
    end

    def current?(view) = view == @current
  end
end
