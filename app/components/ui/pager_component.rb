# frozen_string_literal: true

module Ui
  # The step-through under a paged list. Draws nothing at all when the whole
  # list already fits on one page.
  #
  #   render Ui::PagerComponent.new(paged: @orders)
  class PagerComponent < BaseComponent
    # `label:` distinguishes landmarks when a page has multiple pagers, so a
    # screen reader doesn't read several identical "Pagination"s.
    def initialize(paged:, noun: "item", label: "Pagination", **options)
      @paged = paged
      @noun = noun
      @label = label
      @options = options
    end

    def render? = @paged.paged?

    private

    attr_reader :paged

    # Builds from request.path rather than url_for (which would try to build
    # a route from a bare query hash). Other params ride along, preserving
    # any active filter/search.
    def page_url(number)
      "#{request.path}?#{request.query_parameters.merge(paged.param.to_s => number).to_query}"
    end

    def summary
      "Page #{paged.page} of #{paged.pages} · #{helpers.pluralize(paged.total, @noun)} in all"
    end
  end
end
