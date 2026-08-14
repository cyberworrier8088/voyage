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

    # First in, and with no delay: the title is what a screen is, so it lands
    # while everything under it is still on its way.
    def wrapper_attrs
      merge_attrs("reveal mb-8", @options)
    end
  end
end
