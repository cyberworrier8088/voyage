# frozen_string_literal: true

module Ui
  class PagerComponent < BaseComponent
    # `label:` distinguishes landmarks when several pagers exist, so a screen reader doesn't read duplicate names.
    def initialize(paged:, noun: "item", label: "Pagination", **options)
      @paged = paged
      @noun = noun
      @label = label
      @options = options
    end

    def render? = @paged.paged?

    private

    attr_reader :paged

    def page_url(number)
      "#{request.path}?#{request.query_parameters.merge(paged.param.to_s => number).to_query}"
    end

    def summary
      "Page #{paged.page} of #{paged.pages} · #{helpers.pluralize(paged.total, @noun)} in all"
    end
  end
end
