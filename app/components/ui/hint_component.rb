# frozen_string_literal: true

module Ui
  class HintComponent < BaseComponent
    def initialize(label:, id:, below: false, inline: true, **options)
      @label = label
      @id = id
      @below = below
      @inline = inline
      @options = options
    end

    def call
      tag.span(**root_attrs) do
        tag.button(render(Ui::IconComponent.new(:info)), type: "button", class: "hint__button",
                   aria: { label: @label, describedby: @id }, data: { action: "hint#toggle" }) +
          tag.span(content, role: "tooltip", id: @id, class: "hint__bubble")
      end
    end

    private

    def root_attrs
      options = merge_attrs([ "hint", ("hint--inline" if @inline), ("hint--below" if @below) ], @options)
      data = (options[:data] || {}).dup
      data[:controller] = [ data[:controller], "hint" ].compact.join(" ")
      options.merge(data: data)
    end
  end
end
