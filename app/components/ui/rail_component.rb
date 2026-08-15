# frozen_string_literal: true

module Ui
  # Everything the app draws over a page rather than in it. Three pieces,
  # three corners:
  #
  #   .rail      the destinations, floating down the left
  #   .menu-bar  patch notes, how it works, settings and the way out, top right
  #   .account   your portrait and your name, linking to your page, bottom right
  #
  # One component because it is one Stimulus scope: `menu_controller.js` owns
  # every panel in here, so opening one closes the others. Split in two, one
  # panel would open over another that stayed open behind it.
  class RailComponent < BaseComponent
    # A destination. `gated` marks the staff ones, which the rail draws below a
    # rule and inside a landmark of their own. `art` is a painted item standing
    # in for the glyph; `glyph` stays required as the fallback, or an image
    # that 404s leaves a hole where the mark was.
    #
    # `seal` is the act that opens the key, as a sentence. Present means the
    # key is locked, and the key is still drawn: a rail that grows a new item
    # when you are not looking teaches the layout twice, and a wall you cannot
    # see the far side of is not a checklist. Absent means open.
    class Key < Data.define(:label, :glyph, :href, :active, :gated, :art, :seal)
      def initialize(label:, glyph:, href:, active: false, gated: false, art: nil, seal: nil) = super

      def sealed? = seal.present?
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

    # The corner pill. It is the public page's address, so it shows the
    # username rather than the display name: those are different strings, and
    # the one worth putting in a corner is the one somebody can be found at.
    #
    # A name is assigned by AssignUsernameJob when the way in finishes, so the
    # gap where there is not one yet is seconds long. It still has to lead
    # somewhere, and the map is the only page every account can load.
    def named? = current_user.username.present?

    def account_href = helpers.profile_path(current_user.username)

    def account_label = named? ? "@#{current_user.username}" : current_user.display_name

    def account_aria
      named? ? "Your page, @#{current_user.username}" : "Signed in as #{current_user.display_name}"
    end

    # The inside of the pill, spelled once because it is the same whether the
    # pill is a link or the span that stands in for one before a name lands.
    def account_face
      image_tag(current_user.portrait_url, class: "account__portrait", alt: "",
                aria: { hidden: true }) +
        tag.span(account_label, class: "account__name")
    end

    # Asked at render time rather than at boot, so it cannot be baked into a
    # cached component.
    def dev? = Rails.env.development?

    # The browser compares this against what it has already opened to decide
    # whether the notice key wears its unread dot.
    def notes_stamp = settings.patch_notes_published_at&.to_i

    # The flourishes a visitor can switch off. The keys match
    # app/javascript/settings.js, and so does the last column: the box has to
    # be drawn in the state the browser will actually be in before any script
    # has run, or a dead controller leaves a ticked box next to a silent app.
    # Nothing server-side reads any of this; the choice lives in localStorage.
    SWITCHES = [
      [ "hearth", "Animate the hearth",
        "Off leaves the fire on the home page but stops it moving.", true ],
      [ "typing", "Type out dialogue",
        "Off puts each line of the way in on screen whole.", true ],
      [ "transitions", "Screen transitions",
        "Off drops the wipe and the loading screen between pages.", true ],
      # The one switch that starts off. See DEFAULT_OFF in settings.js. A page
      # that makes a noise nobody asked for is a different order of rudeness
      # from one that moves.
      [ "sound", "Sound",
        "A short chime when something you did lands. Off unless you turn it on.", false ]
    ].freeze

    # Left to right in the order they matter to somebody who has just arrived.
    PANELS = [
      [ "notes", "!", "Patch notes" ],
      [ "help", "?", "How it works" ],
      [ "settings", "⚙", "Settings" ]
    ].freeze

    # One panel, three times over. `label` is spelled once and used twice, as the
    # dialog's accessible name and its visible heading, which is the point of
    # the method: at each call site they were two strings kept in step by hand.
    def panel(name, label, &block)
      tag.div(class: "plate menu-panel absolute right-0 top-[3.25rem] p-5",
              role: "dialog", aria: { label: label },
              data: { menu_target: "panel", panel: name }, hidden: true) do
        tag.p(label, class: "mb-3 font-display text-lg text-brass-400") + capture(&block)
      end
    end

    # A key with art has no plate under it: the painting is the whole control.
    # That also hands focus back to the app's ordinary outline, since
    # `.plate.key-lift:focus-visible` kills the outline because `clip-path`
    # would clip it away, and there is no clip path here.
    def key_classes(active = false, art: nil)
      base = art.present? ? "rail__key rail__key--art key-lift" : "rail__key plate key-lift"
      active ? "#{base} rail__key--here" : base
    end

    def render_key(key)
      return render_sealed_key(key) if key.sealed?

      link_to key.href, class: key_classes(key.active, art: key.art),
                        aria: { current: key.active ? "page" : nil } do
        key_mark(key) + tag.span(key.label, class: "rail__name")
      end
    end

    # A span and not a disabled link: there is nowhere to go, so there should
    # be nothing in the tab order and nothing that answers a click. The act
    # that opens it is the accessible name and the tooltip, because a locked
    # key that will not say what unlocks it is just an absence with a box
    # drawn round it.
    #
    # No art on a sealed key even when the open one has some. The painting is
    # the reward for opening it, and a greyed-out painting reads as a broken
    # image rather than as a locked door.
    def render_sealed_key(key)
      tag.span(class: "#{key_classes} rail__key--sealed",
               title: key.seal, aria: { label: "#{key.label}. #{key.seal}" }) do
        tag.span("✧", class: "rail__glyph", aria: { hidden: true }) +
          tag.span(key.label, class: "rail__name") +
          tag.span(key.seal, class: "rail__seal")
      end
    end

    # Both marks are hidden from anything reading aloud: the caption under them
    # is the key's accessible name, and a mark that announced itself too would
    # have every destination read out twice.
    #
    # The art is addressed from the root because it lives in `public/`, not in
    # the pipeline, so a bare "inventory.webp" would send Propshaft looking for a
    # logical path that does not exist.
    def key_mark(key)
      return tag.span(key.glyph, class: "rail__glyph", aria: { hidden: true }) if key.art.blank?

      image_tag key.art, class: "rail__art", alt: "", aria: { hidden: true }
    end

    # Glyph only, so the name lives in `aria-label`: three captions across a
    # corner would be a toolbar sitting where the page's content starts.
    def corner_key(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon, label: label,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "key", panel: panel,
                action: "menu#toggle", menu_panel_param: panel })
    end
  end
end
