# frozen_string_literal: true

module Ui
  class PageHeaderComponent < BaseComponent
    renders_many :actions

    def initialize(title:, description: nil, back: nil, back_label: "Back", dense: false, centered: false)
      @title = title
      @description = description
      @back = back
      @back_label = back_label
      @dense = dense
      @centered = centered
    end

    private

    attr_reader :title, :description, :back, :back_label, :dense, :centered
  end
end
