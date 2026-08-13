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
      default: "plate rivets",
      sunken: "plate plate-sunken",
      # For the "submissions are locked" and error states.
      warning: "plate plate-warning rivets",
      success: "plate plate-success rivets"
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

    # `reveal`: a panel deals itself in rather than being there already. It is
    # on the component and not on the pages so that every boxed region in the
    # app arrives the same way — a screen where two of five panels animate
    # reads as a bug rather than as a style.
    def wrapper_attrs
      merge_attrs([ TONES[@tone], "reveal overflow-hidden" ], @options)
    end

    def body_classes = padded ? "p-5 sm:p-6" : ""
  end
end
