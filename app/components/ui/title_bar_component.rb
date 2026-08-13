# frozen_string_literal: true

module Ui
  # The row of glyph keys pinned to the top-right corner of every page: patch
  # notes, how-it-works, and settings, each opening one panel beneath it.
  #
  # It started life inside the home page's fire section and now lives in the
  # layout, so a signed-in participant keeps the same two keys they met on the
  # way in. That means one `fixed` bar rather than one absolutely positioned
  # inside a hero, which is also why the panels hang off a `relative` wrapper
  # here instead of off the section.
  #
  # Everything it does is client-side; there is no server state to pass in
  # beyond the settings the panels read.
  class TitleBarComponent < BaseComponent
    def initialize(settings:)
      @settings = settings
    end

    private

    attr_reader :settings

    def patch_notes? = settings.patch_notes?

    # The reset key is a development convenience and nothing else. Asked here
    # rather than in the template so there is one place to read the rule, and
    # asked at render time rather than at boot so it cannot be baked into a
    # cached component.
    def dev? = Rails.env.development?

    # The browser compares this against what it has already opened to decide
    # whether the notice key wears its unread dot.
    def notes_stamp = settings.patch_notes_published_at&.to_i

    # Keys share a corner, so the panels are mutually exclusive and share one
    # position: directly under the bar, right-aligned with it.
    PANEL_POSITION = "absolute right-0 top-[3.25rem]"

    # The flourishes a visitor can switch off, in the order they meet them. The
    # keys match app/javascript/settings.js, which is the only place they mean
    # anything: nothing server-side reads them, so a choice belongs to the
    # browser it was made in.
    SWITCHES = [
      [ "hearth", "Animate the hearth",
        "Off leaves the fire on the home page but stops it moving." ],
      [ "typing", "Type out dialogue",
        "Off puts each line of the way in on screen whole." ],
      [ "transitions", "Screen transitions",
        "Off drops the wipe and the loading screen between pages." ]
    ].freeze

    def key(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon, label: label,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "key", panel: panel,
                action: "menu#toggle", menu_panel_param: panel })
    end
  end
end
