# frozen_string_literal: true

module Ui
  # Steps laid out left to right over one filled shape whose height at each step is scaled to the largest value.
  class FunnelChartComponent < BaseComponent
    COLUMN = 100
    HEIGHT = 120
    PLATEAU = 0.5

    Step = Data.define(:label, :value, :share, :note)

    def initialize(steps:, **options)
      @steps = steps.map { |step| Step.new(label: step[:label], value: step[:value], share: step[:share], note: step[:note]) }
      @options = options
    end

    def call
      tag.div(**merge_attrs("funnel", @options), style: "--funnel-steps: #{@steps.size}") do
        safe_join([ step_cells, shape ])
      end
    end

    private

    def step_cells
      tag.ol(class: "funnel__steps") do
        safe_join(@steps.map do |step|
          tag.li(class: "funnel__step") do
            safe_join([
              tag.span(step.label, class: "funnel__label"),
              tag.span(class: "funnel__figure") do
                safe_join([
                  tag.span(step.value, class: "tally"),
                  (tag.span(step.share, class: "funnel__share") if step.share),
                  (tag.span(step.note, class: "funnel__note") if step.note)
                ].compact)
              end
            ])
          end
        end)
      end
    end

    def shape
      width = COLUMN * @steps.size
      tag.svg(viewBox: "0 0 #{width} #{HEIGHT}", preserveAspectRatio: "none", class: "funnel__svg", "aria-hidden": true) do
        dividers = (1...@steps.size).map do |i|
          tag.line(x1: i * COLUMN, x2: i * COLUMN, y1: 0, y2: HEIGHT, class: "funnel__divider")
        end
        safe_join([ *dividers, tag.polygon(points: outline, class: "funnel__fill") ])
      end
    end

    def outline
      max = [ @steps.map { |step| step.value.to_f }.max.to_f, 1e-9 ].max
      inset = COLUMN * (1 - PLATEAU) / 2
      top = @steps.each_with_index.flat_map do |step, i|
        half = [ HEIGHT / 2.0 * step.value.to_f / max, 0.5 ].max
        [ [ i * COLUMN + inset, HEIGHT / 2.0 - half ], [ (i + 1) * COLUMN - inset, HEIGHT / 2.0 - half ] ]
      end
      bottom = top.reverse.map { |x, y| [ x, HEIGHT - y ] }
      (top + bottom).map { |x, y| "#{x.round(1)},#{y.round(1)}" }.join(" ")
    end
  end
end
