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

    # `scrolls` puts the body on a scrolling pane and leaves the header and the
    # footer where they are. It is the only way a panel is allowed to scroll:
    # `.card::before` paints the fill as an absolutely positioned layer, and an
    # absolutely positioned child of a scroll container scrolls with the
    # content, so a card told to scroll scrolls its own background out from
    # under its text and shows the brass edge underneath. The caller still has
    # to give the panel a height to scroll within.
    def initialize(title: nil, subtitle: nil, tone: :default, padded: true, scrolls: false,
                   **options)
      @title = title
      @subtitle = subtitle
      @tone = TONES.key?(tone) ? tone : :default
      @padded = padded
      @scrolls = scrolls
      @options = options
    end

    private

    attr_reader :title, :subtitle, :padded, :scrolls

    def header? = title.present? || subtitle.present? || actions?

    def wrapper_attrs
      merge_attrs([ TONES[@tone], "overflow-hidden" ], @options)
    end

    def body_classes
      [ padded ? "p-5 sm:p-6" : nil, scrolls ? "card-scroll" : nil ].compact.join(" ")
    end
  end
end
