# frozen_string_literal: true

module Ui
  # The title block at the top of every page. Centralised so heading size,
  # the gilded treatment and the eyebrow rule stay identical everywhere.
  class PageHeaderComponent < BaseComponent
    renders_many :actions

    def initialize(title:, eyebrow: nil, description: nil, **options)
      @title = title
      @eyebrow = eyebrow
      @description = description
      @options = options
    end

    private

    attr_reader :title, :eyebrow, :description

    def wrapper_attrs
      merge_attrs("mb-8", @options)
    end
  end
end
