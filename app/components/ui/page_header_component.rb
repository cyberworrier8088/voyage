# frozen_string_literal: true

module Ui
  class PageHeaderComponent < BaseComponent
    renders_many :actions

    def initialize(title:, eyebrow: nil, description: nil, dense: false)
      @title = title
      @eyebrow = eyebrow
      @description = description
      @dense = dense
    end

    private

    attr_reader :title, :eyebrow, :description, :dense
  end
end
