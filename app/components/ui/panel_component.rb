# frozen_string_literal: true

module Ui
  # The card. Every boxed region in the app is one of these, so panel padding,
  # border and glow are defined exactly once.
  #
  #   render Ui::PanelComponent.new(title: "Your submissions") do |panel|
  #     panel.with_action { render Ui::ButtonComponent.new(...) }
  #     "body"
  #   end
  class PanelComponent < BaseComponent
    renders_many :actions
    renders_one :footer

    TONES = {
      default: "card card-corners",
      sunken: "card card-sunken",
      # For the "submissions are locked" and error states.
      warning: "card card-warning card-corners",
      success: "card card-success card-corners"
    }.freeze

    def initialize(title: nil, subtitle: nil, tone: :default, padded: true, **options)
      @title = title
      @subtitle = subtitle
      @tone = TONES.key?(tone) ? tone : :default
      @padded = padded
      @options = options
    end

    private

    attr_reader :title, :subtitle, :padded

    def header? = title.present? || subtitle.present? || actions?

    def wrapper_attrs
      merge_attrs([ TONES[@tone], "overflow-hidden" ], @options)
    end

    def body_classes = padded ? "p-5 sm:p-6" : ""
  end
end
