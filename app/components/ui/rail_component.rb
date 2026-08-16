# frozen_string_literal: true

module Ui
  # The rail, the menu bar and the account pill: everything drawn over a page
  # rather than in it. One component because it is one Stimulus scope, so
  # `menu_controller.js` can close one panel when another opens.
  class RailComponent < BaseComponent
    # `gated` marks the staff keys, drawn below a rule. `art` is a painted item
    # standing in for the glyph, which stays required as the fallback so a 404
    # does not leave a hole. `seal` is the act that opens a locked key, as a
    # sentence; a locked key is still drawn, so the rail never grows under you.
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

    def open_keys = keys.reject(&:gated)
    def gated_keys = keys.select(&:gated)

    def patch_notes? = settings.patch_notes?

    # The pill is the public page's address, so it shows the username. There is
    # a seconds-long gap before AssignUsernameJob picks one, and the pill still
    # has to lead somewhere.
    def named? = current_user.username.present?

    def account_href = helpers.profile_path(current_user.username)

    def account_label = named? ? "@#{current_user.username}" : current_user.display_name

    def account_aria
      named? ? "Your page, @#{current_user.username}" : "Signed in as #{current_user.display_name}"
    end

    def account_face
      image_tag(current_user.portrait_url, class: "account__portrait", alt: "",
                aria: { hidden: true }) +
        tag.span(account_label, class: "account__name")
    end

    def dev? = Rails.env.development?

    def notes_stamp = settings.patch_notes_published_at&.to_i

    # Keys and defaults must match app/javascript/settings.js: the box is drawn
    # in the state the browser will be in before any script runs, or a dead
    # controller leaves a ticked box next to a silent app. Nothing server-side
    # reads this; the choice lives in localStorage.
    SWITCHES = [
      [ "hearth", "Animate the hearth",
        "Off leaves the fire on the home page but stops it moving.", true ],
      [ "typing", "Type out dialogue",
        "Off puts each line of the way in on screen whole.", true ],
      [ "transitions", "Screen transitions",
        "Off drops the wipe and the loading screen between pages.", true ],
      # The one switch that starts off. See DEFAULT_OFF in settings.js.
      [ "sound", "Sound",
        "A short chime when something you did lands. Off unless you turn it on.", false ]
    ].freeze

    PANELS = [
      [ "notes", "!", "Patch notes" ],
      [ "help", "?", "How it works" ],
      [ "settings", "⚙", "Settings" ]
    ].freeze

    # `label` is the dialog's accessible name and its visible heading, which is
    # the point of the method: they were two strings kept in step by hand.
    def panel(name, label, &block)
      tag.div(class: "plate menu-panel absolute right-0 top-[3.25rem] p-5",
              role: "dialog", aria: { label: label },
              data: { menu_target: "panel", panel: name }, hidden: true) do
        tag.p(label, class: "mb-3 font-display text-lg text-brass-400") + capture(&block)
      end
    end

    # A key with art has no plate under it, so it also gets the ordinary focus
    # outline back: `.plate.key-lift:focus-visible` kills the outline because
    # `clip-path` would clip it away, and there is no clip path here.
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

    # A span and not a disabled link: nowhere to go, so nothing in the tab
    # order. The act that opens it is the accessible name and the tooltip. No
    # art either: a greyed-out painting reads as a broken image.
    def render_sealed_key(key)
      tag.span(class: "#{key_classes} rail__key--sealed",
               title: key.seal, aria: { label: "#{key.label}. #{key.seal}" }) do
        tag.span("✧", class: "rail__glyph", aria: { hidden: true }) +
          tag.span(key.label, class: "rail__name") +
          tag.span(key.seal, class: "rail__seal")
      end
    end

    # Hidden from screen readers: the caption is already the key's name. The
    # art is addressed from the root because it lives in `public/` rather than
    # the pipeline, so Propshaft would not find a bare logical path.
    def key_mark(key)
      return tag.span(key.glyph, class: "rail__glyph", aria: { hidden: true }) if key.art.blank?

      image_tag key.art, class: "rail__art", alt: "", aria: { hidden: true }
    end

    def corner_key(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon, label: label,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "key", panel: panel,
                action: "menu#toggle", menu_panel_param: panel })
    end
  end
end
