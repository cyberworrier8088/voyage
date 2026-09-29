# frozen_string_literal: true

module Ui
  class PageHeaderComponent < BaseComponent
    renders_many :actions

    def initialize(title:, description: nil, back: nil, back_label: "Back", dense: false)
      @title = title
      @description = description
      @back = back
      @back_label = back_label
      @dense = dense
    end

    private

    attr_reader :title, :description, :back, :back_label, :dense
  end
end
