# frozen_string_literal: true

module Ui
  # Labelled horizontal bars scaled to the largest value, with the figure printed beside each.
  class BarListComponent < BaseComponent
    Row = Data.define(:label, :value, :display, :note)

    def initialize(rows:, tone: :grape, **options)
      @rows = rows.map { |row| Row.new(label: row[:label], value: row[:value].to_f, display: row[:display] || row[:value], note: row[:note]) }
      @tone = tone
      @options = options
    end

    def call
      max = [ @rows.map(&:value).max.to_f, 1e-9 ].max
      tag.dl(**merge_attrs("bar-list", @options)) do
        safe_join(@rows.map do |row|
          tag.div(class: "bar-list__row") do
            safe_join([
              tag.dt(row.label, class: "bar-list__label"),
              tag.dd(class: "bar-list__track") do
                tag.span(class: "bar-list__bar bar-list__bar--#{@tone}", style: "width: #{(row.value / max * 100).round(1)}%")
              end,
              tag.dd(class: "bar-list__value") do
                safe_join([ tag.span(row.display, class: "tally"), (tag.span(row.note, class: "bar-list__note") if row.note) ].compact)
              end
            ])
          end
        end)
      end
    end
  end
end
