# frozen_string_literal: true

module Ui
  class PanelComponent < BaseComponent
    renders_many :actions
    renders_one :footer

    TONES = %i[default sunken warning success ink].freeze
    ACCENTS = %i[grape gold sky green red pink blue plain].freeze

    def initialize(title: nil, subtitle: nil, tone: :default, accent: :grape, padded: true,
                   scrolls: false, dense: false, **options)
      @title = title
      @subtitle = subtitle
      @tone = TONES.include?(tone) ? tone : :default
      @accent = ACCENTS.include?(accent) ? accent : :grape
      @padded = padded
      @scrolls = scrolls
      @dense = dense
      @options = options
    end

    private

    attr_reader :title, :subtitle, :padded, :scrolls

    def header? = title.present? || subtitle.present? || actions?

    def wrapper_attrs
      merge_attrs([ "plate overflow-hidden", ("plate--#{@tone}" unless @tone == :default),
                    ("plate--accent-#{@accent}" unless @accent == :grape), ("plate--dense" if @dense) ], @options)
    end

    def body_classes
      class_names("plate__body", (padded ? nil : "!p-0"), (scrolls ? "plate-scroll" : nil))
    end
  end
end
