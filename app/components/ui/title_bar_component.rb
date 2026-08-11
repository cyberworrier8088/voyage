# frozen_string_literal: true

module Ui
  # The row of glyph keys pinned to the top-right corner of every page: patch
  # notes, how-it-works, and settings, each opening one panel beneath it.
  #
  # It started life inside the home page's fire section and now lives in the
  # layout, so a signed-in participant keeps the same two keys they met on the
  # way in. That means one `fixed` bar rather than one absolutely positioned
  # inside a hero — which is also why the panels hang off a `relative` wrapper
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

    # The browser compares this against what it has already opened to decide
    # whether the notice key wears its unread dot.
    def notes_stamp = settings.patch_notes_published_at&.to_i

    # Keys share a corner, so the panels are mutually exclusive and share one
    # position: directly under the bar, right-aligned with it.
    PANEL_POSITION = "absolute right-0 top-[3.25rem]"

    def key(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon, label: label,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "key", panel: panel,
                action: "menu#toggle", menu_panel_param: panel })
    end
  end
end
