# frozen_string_literal: true

module Ui
  # The step-through under a paged list. Draws nothing at all when the whole
  # list already fits on one page.
  #
  #   render Ui::PagerComponent.new(paged: @orders)
  class PagerComponent < BaseComponent
    # `noun:` names what is being counted, `label:` names the list itself: a
    # page carrying more than one pager needs each landmark to say which list it
    # steps through, or a screen reader reads four identical "Pagination"s.
    def initialize(paged:, noun: "item", label: "Pagination", **options)
      @paged = paged
      @noun = noun
      @label = label
      @options = options
    end

    def render? = @paged.paged?

    private

    attr_reader :paged

    # The path this page is already on with one parameter changed, rather than
    # `url_for`: a pager never leaves its own route, and handing `url_for` a
    # bare query hash makes it try to build a route out of it.
    #
    # Every other parameter rides along, so paging a filtered or searched list
    # keeps the filter and the search.
    def page_url(number)
      "#{request.path}?#{request.query_parameters.merge(paged.param.to_s => number).to_query}"
    end

    def summary
      "Page #{paged.page} of #{paged.pages} · #{helpers.pluralize(paged.total, @noun)} in all"
    end
  end
end
