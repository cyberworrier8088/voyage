# frozen_string_literal: true

module Ui
  # The title block at the top of every page. Centralised so heading size, the
  # banner card and the eyebrow rule stay identical everywhere.
  class PageHeaderComponent < BaseComponent
    renders_many :actions

    def initialize(title:, eyebrow: nil, description: nil)
      @title = title
      @eyebrow = eyebrow
      @description = description
    end

    private

    attr_reader :title, :eyebrow, :description
  end
end
