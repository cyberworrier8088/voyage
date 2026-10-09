# frozen_string_literal: true

module Ui
  # A native <dialog> opened with showModal(), so focus trapping, Escape and the
  # top layer come from the browser. Open it from a `dialog` controller wrapper
  # (`dialog#open`) or by calling showModal() on it from another controller.
  #
  # `inline: true` renders it open and in-flow for visitors without JavaScript;
  # `open: true` shows it modally as soon as it connects.
  class DialogComponent < BaseComponent
    renders_one :heading

    def initialize(id:, title: nil, labelled_by: nil, close: false, wide: false, scrolls: false,
                   inline: false, open: false, panel_class: nil, **options)
      @id = id
      @title = title
      @labelled_by = labelled_by
      @close = close
      @wide = wide
      @scrolls = scrolls
      @inline = inline
      @open = open
      @panel_class = panel_class
      @options = options
    end

    private

    attr_reader :id, :title, :close, :inline, :open

    def title_id = "#{id}-title"

    def header? = title.present? || heading? || close

    def dialog_attrs
      data = (@options[:data] || {}).dup
      data[:controller] = [ "modal", data[:controller] ].compact.join(" ")
      data[:action] = [ "pointerdown->modal#backdrop", data[:action] ].compact.join(" ")
      data[:modal_open_value] = true if open
      data[:modal_inline_value] = true if inline || open
      merge_attrs([ "gate", ("gate--inline" if inline || open) ],
                  @options.merge(id: id, open: (inline || open) || nil, data: data,
                                 aria: { labelledby: @labelled_by || ((title_id if title.present? || heading?)) }))
    end

    def panel_classes
      class_names("plate gate__panel", ("gate__panel--wide" if @wide), ("gate__panel--scroll" if @scrolls),
                  @panel_class)
    end
  end
end
