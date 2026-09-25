# frozen_string_literal: true

module Ui
  class DefinitionListComponent < BaseComponent
    renders_many :rows, "RowComponent"

    class RowComponent < BaseComponent
      def initialize(label:, value: nil, mono: false, empty: "—")
        @label = label
        @value = value
        @mono = mono
        @empty = empty
      end

      def call
        tag.div(class: "kv") do
          safe_join([
            tag.dt(@label, class: "caps-label"),
            tag.dd(displayed_value, class: value_classes)
          ])
        end
      end

      private

      def displayed_value
        return content if content?
        @value.presence || @empty
      end

      def value_classes
        blank = !content? && @value.blank?
        class_names("kv__value", @mono ? "font-mono text-xs" : nil, blank ? "kv__value--empty" : nil)
      end
    end

    def initialize(inline: false)
      @inline = inline
    end

    def call
      tag.dl(class: ("kv-list--inline" if @inline)) { safe_join(rows) }
    end
  end
end
