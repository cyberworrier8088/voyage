# frozen_string_literal: true

module Ui
  # Label/value rows for the admin panel's record detail views.
  #
  #   render Ui::DefinitionListComponent.new do |list|
  #     list.with_row(label: "Email", value: user.email)
  #     list.with_row(label: "Slack ID", value: user.slack_id, mono: true)
  #   end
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
        tag.div(class: "flex flex-wrap items-baseline justify-between gap-2 py-2.5") do
          safe_join([
            tag.dt(@label, class: "text-xs font-semibold uppercase tracking-[0.14em] text-parchment-500"),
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
        base = "text-sm text-right"
        blank = !content? && @value.blank?
        [ base, @mono ? "font-mono text-xs" : nil,
          blank ? "text-parchment-500" : "text-parchment-100" ].compact.join(" ")
      end
    end

    def call
      tag.dl(class: "divide-y divide-night-400/25") { safe_join(rows) }
    end
  end
end
