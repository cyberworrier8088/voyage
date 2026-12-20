# frozen_string_literal: true

module Ui
  # A server-drawn SVG line chart; series share one y-axis that starts at zero.
  class LineChartComponent < BaseComponent
    WIDTH = 960
    HEIGHT = 240
    PAD = { top: 14, right: 14, bottom: 28, left: 44 }.freeze
    TONES = %i[grape sky gold green red].freeze

    Series = Data.define(:label, :values, :tone)

    # `format` turns a y value into its label, e.g. ->(v) { "#{(v * 100).round}%" } for ratios.
    def initialize(series:, x_labels:, title:, format: ->(value) { value.round.to_s }, **options)
      @series = series.map { |s| Series.new(label: s[:label], values: s[:values], tone: TONES.include?(s[:tone]) ? s[:tone] : :grape) }
      @x_labels = x_labels
      @title = title
      @format = format
      @options = options
    end

    private

    attr_reader :series, :x_labels, :title, :format

    def figure_attrs
      attrs = merge_attrs("line-chart", @options)
      attrs.merge(tabindex: 0, data: (attrs[:data] || {}).merge(
        controller: "line-chart",
        line_chart_points_value: points.to_json,
        action: "pointermove->line-chart#point pointerdown->line-chart#point pointerleave->line-chart#clear " \
                "keydown->line-chart#step focus->line-chart#focus blur->line-chart#clear"
      ))
    end

    # What the hover readout shows at each x position; values are already formatted.
    def points
      { xs: points_count.times.map { |i| x(i).round(1) },
        labels: x_labels,
        series: series.map do |s|
          { ys: s.values.map { |value| value && y(value).round(1) },
            values: s.values.map { |value| value && format.call(value) } }
        end }
    end

    def points_count = series.map { |s| s.values.size }.max.to_i

    # Counts round up to an even number so the middle gridline lands on a whole value.
    def max
      @max ||= begin
        top = series.flat_map(&:values).compact.max.to_f
        top > 1 ? (top.ceil + top.ceil % 2).to_f : [ top, 1e-9 ].max
      end
    end

    def x(index)
      span = WIDTH - PAD[:left] - PAD[:right]
      PAD[:left] + (points_count <= 1 ? span / 2.0 : span * index / (points_count - 1).to_f)
    end

    def y(value) = PAD[:top] + (HEIGHT - PAD[:top] - PAD[:bottom]) * (1 - (value.to_f / max))

    # Gaps (nil) split the line so a missing week isn't drawn as zero.
    def segments(values)
      values.each_with_index.chunk_while { |(a, _), (b, _)| !a.nil? && !b.nil? }
            .map { |run| run.reject { |value, _| value.nil? } }
            .reject(&:empty?)
            .map { |run| run.map { |value, i| [ x(i).round(1), y(value).round(1) ] } }
    end

    def last_point(values)
      index = values.rindex { |value| !value.nil? }
      index && [ x(index), y(values[index]) ]
    end

    def gridlines = [ 0, max / 2, max ]

    def label_indexes
      return [] if x_labels.empty?

      [ 0, x_labels.size / 2, x_labels.size - 1 ].uniq
    end
  end
end
