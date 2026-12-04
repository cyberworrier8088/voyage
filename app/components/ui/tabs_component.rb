# frozen_string_literal: true

module Ui
  # The tab row for a Stimulus controller that swaps panels: `tabs` by default; `book` and `avatar` reuse it.
  # `tabs` maps each key to a label, or to { label:, class:, action: } for a tab that needs more.
  class TabsComponent < BaseComponent
    def initialize(tabs:, current:, key:, id:, label:, controller: "tabs", select: "select", arrows: true,
                   panel_id: nil, tab_class: "tab", size: nil, orientation: nil, **options)
      @tabs = tabs.to_h { |name, spec| [ name.to_s, spec.is_a?(Hash) ? spec : { label: spec } ] }
      @current = current.to_s
      @key = key
      @id = id
      @label = label
      @controller = controller
      @select = select
      @arrows = arrows
      @panel_id = panel_id || "#{id}-panel"
      @tab_class = tab_class
      @size = size
      @orientation = orientation
      @options = options
    end

    def call
      tag.div(role: "tablist", aria: { label: @label, orientation: @orientation },
              **merge_attrs(row_class, @options)) do
        safe_join(@tabs.map { |name, spec| tab(name, spec) })
      end
    end

    private

    def row_class
      return [] unless @tab_class == "tab"

      [ "tabs", ("tabs--sm" if @size == :sm) ]
    end

    def tab(name, spec)
      current = name == @current
      actions = [ "#{@controller}##{@select}", ("keydown->#{@controller}#move" if @arrows), spec[:action] ]
      tag.button(spec[:label], type: "button", role: "tab", id: "#{@id}-tab-#{name}",
                 class: class_names(@tab_class, spec[:class]),
                 aria: { controls: "#{@panel_id}-#{name}", selected: current.to_s },
                 tabindex: (current ? 0 : -1 if @arrows),
                 data: { "#{@controller}-target": "tab", @key => name, action: actions.compact.join(" ") })
    end
  end
end
