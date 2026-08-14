# frozen_string_literal: true

module Ui
  # Everything the app draws over a page rather than in it, in one component
  # because it is all one Stimulus scope. Three pieces, three corners:
  #
  #   .rail      the destinations, floating down the left
  #   .menu-bar  patch notes, how it works and settings, top right
  #   .account   who you are and the way out, bottom right
  #
  # The rail replaced the signpost, which was an 18rem sidebar of timber
  # plates — a real column in the layout, which meant that below `lg` it had to
  # become an off-canvas drawer behind a ☰: a `<details>`, a scrim, a
  # controller, an `inert` seal and one breakpoint spelled once in CSS and
  # again in JavaScript. A column of keys narrow enough to float never needed
  # to get out of the way, so none of that survives. The rail on a phone is the
  # rail on a desk with smaller captions.
  #
  # The three panel keys and the account are not in the rail. They are what
  # they always were and where they always were — glyph keys in the top-right
  # corner, and an account control of its own — because they are not places to
  # go. The rail is a list of destinations; these are the app talking about
  # itself.
  #
  # They are all in one component regardless, and that is the load-bearing
  # part: `menu_controller.js` owns every panel in here from a single scope, so
  # opening one closes the others. Split across two components it would be two
  # controllers that cannot see each other, and the account panel would open
  # over a settings panel that stayed open behind it.
  class RailComponent < BaseComponent
    # A destination. `gated` marks the ones a plain participant does not have —
    # the review queue and the admin area — which the rail draws below a rule
    # and inside a landmark of their own.
    class Key < Data.define(:label, :glyph, :href, :active, :gated)
      def initialize(label:, glyph:, href:, active: false, gated: false) = super
    end

    def initialize(current_user:, settings:, keys: [])
      @current_user = current_user
      @settings = settings
      @keys = keys
    end

    private

    attr_reader :current_user, :settings, :keys

    # Split rather than sorted: the caller's order is the order they appear in,
    # and this only decides which side of the rule each one falls on.
    def open_keys = keys.reject(&:gated)
    def gated_keys = keys.select(&:gated)

    def patch_notes? = settings.patch_notes?

    # The reset key is a development convenience and nothing else. Asked here
    # rather than in the template so there is one place to read the rule, and
    # asked at render time rather than at boot so it cannot be baked into a
    # cached component.
    def dev? = Rails.env.development?

    # The browser compares this against what it has already opened to decide
    # whether the notice key wears its unread dot.
    def notes_stamp = settings.patch_notes_published_at&.to_i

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

    # The three in the corner, left to right in the order they matter to
    # somebody who has just arrived: what is new, what any of this is, and what
    # they can turn off.
    PANELS = [
      [ "notes", "!", "Patch notes" ],
      [ "help", "?", "How it works" ],
      [ "settings", "⚙", "Settings" ]
    ].freeze

    # Keys share a corner, so the panels are mutually exclusive and share one
    # position: directly under the bar, right-aligned with it.
    PANEL_POSITION = "absolute right-0 top-[3.25rem]"

    # The account's panel opens upwards instead, because its control is at the
    # bottom of the screen and a panel hung below it would open off the page.
    ACCOUNT_PANEL_POSITION = "absolute right-0 bottom-[3.25rem]"

    def key_classes(active = false)
      base = "rail__key plate key-lift"
      active ? "#{base} rail__key--here" : base
    end

    # One key, drawn the same on either side of the rule. The glyph is hidden
    # from anything reading aloud and the name is not: the caption is the key's
    # accessible name, so what gets announced is the string everybody else is
    # looking at.
    def render_key(key)
      link_to key.href, class: key_classes(key.active),
                        aria: { current: key.active ? "page" : nil } do
        tag.span(key.glyph, class: "rail__glyph", aria: { hidden: true }) +
          tag.span(key.label, class: "rail__name")
      end
    end

    # The three in the corner. Glyph only, so the name lives in `aria-label` —
    # unlike a key in the rail, which carries its name as visible text. The
    # difference is the space: a caption under a key in a column costs nothing,
    # and three captions across a corner would be a toolbar sitting where every
    # page's first line of content starts.
    def corner_key(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon, label: label,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "key", panel: panel,
                action: "menu#toggle", menu_panel_param: panel })
    end
  end
end
