# frozen_string_literal: true

module Ui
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
