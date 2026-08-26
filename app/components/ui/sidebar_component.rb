# frozen_string_literal: true

module Ui
  # The sidebar, the menu bar and the account pill: everything drawn over a page
  # rather than in it. One component because it is one Stimulus scope, so
  # `menu_controller.js` can close one panel when another opens.
  class SidebarComponent < BaseComponent
    # `gated` marks the staff links, drawn below a rule. `art` is a painted item
    # standing in for the glyph, which stays required as the fallback so a 404
    # does not leave a hole. `lock` is the act that opens a locked link, as a
    # sentence; a locked link is still drawn, so the sidebar never grows under you.
    class Link < Data.define(:label, :glyph, :href, :active, :gated, :art, :lock)
      def initialize(label:, glyph:, href:, active: false, gated: false, art: nil, lock: nil) = super

      def locked? = lock.present?
    end

    def initialize(current_user:, settings:, links: [])
      @current_user = current_user
      @settings = settings
      @links = links
    end

    private

    attr_reader :current_user, :settings, :links

    def open_links = links.reject(&:gated)
    def gated_links = links.select(&:gated)

    def patch_notes? = settings.patch_notes?

    # The pill is the public page's address, so it shows the username. There is
    # a seconds-long gap before AssignUsernameJob picks one, and the pill still
    # has to lead somewhere.
    def named? = current_user.username.present?

    def account_href = helpers.profile_path(current_user.username)

    def account_label = named? ? "@#{current_user.username}" : current_user.display_name

    def account_aria = named? ? "Your page, @#{current_user.username}." : "#{current_user.display_name}."

    def account_face
      safe_join([
        image_tag(current_user.portrait_url, class: "account__portrait", alt: "",
                  aria: { hidden: true }),
        tag.span(account_label, class: "account__name")
      ])
    end

    # The two numbers worth carrying on every page. Neither is a link: the streak
    # has no page of its own, and coins are earned everywhere rather than on one
    # page, so a click would have to guess where to go. What they do have is a
    # sentence each, because a bare number beside a name teaches nobody what it
    # counts or what breaks it.
    def streak = @streak ||= current_user.streak_days

    def freezes = @freezes ||= current_user.streak_freezes

    def streak_hint
      minutes = (settings.streak_threshold_seconds / 60.0).round
      "#{helpers.pluralize(streak, 'day')} streak. Track #{helpers.pluralize(minutes, 'minute')} " \
        "in a day to keep it going. Today still counts until midnight. #{freeze_hint}"
    end

    # Said in what a freeze does rather than what it is called: somebody reading
    # a tooltip for the first time has no idea a freeze covers a missed day.
    def freeze_hint
      return "No freezes left. The next missed day will break your streak." if freezes.zero?

      "You have #{helpers.pluralize(freezes, 'freeze')}. " \
        "Each one saves your streak if you miss a day."
    end

    # What they are for, and nothing about where: no shop exists yet, so naming
    # a place to spend them would be inventing one.
    def coins_hint
      "#{helpers.pluralize(coins, 'coin')} earned. They are yours to spend."
    end

    def gems_hint
      return "No gems yet." if gems.zero?

      "#{helpers.pluralize(gems, 'gem')} earned."
    end

    def streak_tally = tally("streak", "☀", streak, streak_hint)

    def coin_tally = tally("coins", "◈", coins, coins_hint)

    def gem_tally = tally("gems", "◆", gems, gems_hint)

    # A number, the sentence explaining it, and a way to read that sentence
    # without a mouse.
    #
    # `title` alone was the whole explanation, and a phone has no hover to show
    # it with, on an audience who are mostly on phones. The button opens the
    # same words in a native popover: no controller, no listener, and the
    # browser handles closing it on Escape or on a press outside.
    #
    # The number itself is a target rather than bare text, because
    # `tally_controller` counts it up from whatever this tab last saw. The
    # `aria-label` is the sentence and carries the real figure, so the digits
    # ticking upward are never what assistive tech is reading.
    def tally(name, glyph, count, sentence)
      id = "account-note-#{name}"

      safe_join([
        tag.button(type: "button", class: "account__#{name} tap-target",
                   title: sentence, aria: { label: sentence, details: id },
                   popovertarget: id,
                   data: { controller: "tally", tally_key_value: name,
                           tally_amount_value: count }) do
          safe_join([ tag.span(glyph, class: "account__glyph", aria: { hidden: true }),
                      tag.span(number_with_delimiter(count), class: "tally",
                               data: { tally_target: "count" }) ], " ")
        end,
        tag.div(sentence, id: id, popover: true, class: "card account__note p-4 text-sm")
      ])
    end

    def coins = @coins ||= current_user.coins

    def gems = @gems ||= current_user.gems

    def latest_project = @latest_project ||= current_user.projects.newest_first.first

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
        "Off puts each line of onboarding on screen whole.", true ],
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
    # The heading stays put and the body scrolls under it, on a pane of its own:
    # a card's fill is an absolutely positioned layer, so a card asked to scroll
    # scrolls its own background out from under its text.
    def panel(name, label, &block)
      tag.div(class: "card menu-panel absolute right-0 top-[3.25rem] p-5",
              role: "dialog", aria: { label: label },
              data: { menu_target: "panel", panel: name }, hidden: true) do
        tag.p(label, class: "mb-3 font-display text-lg text-brass-400") +
          tag.div(capture(&block), class: "card-scroll")
      end
    end

    # A link with art has no card under it, so it also gets the ordinary focus
    # outline back: `.card.lift:focus-visible` kills the outline because
    # `clip-path` would clip it away, and there is no clip path here.
    def link_classes(active = false, art: nil)
      base = art.present? ? "sidebar__link sidebar__link--art lift" : "sidebar__link card lift"
      active ? "#{base} sidebar__link--here" : base
    end

    def render_link(link)
      return render_locked_link(link) if link.locked?

      link_to link.href, class: link_classes(link.active, art: link.art),
                        aria: { current: link.active ? "page" : nil } do
        link_mark(link) + tag.span(link.label, class: "sidebar__name")
      end
    end

    # A span and not a disabled link: nowhere to go, so nothing in the tab
    # order. The act that opens it is the accessible name and the tooltip. No
    # art either: a greyed-out painting reads as a broken image.
    def render_locked_link(link)
      tag.span(class: "#{link_classes} sidebar__link--locked",
               title: link.lock, aria: { label: "#{link.label}. #{link.lock}" }) do
        tag.span("✧", class: "sidebar__glyph", aria: { hidden: true }) +
          tag.span(link.label, class: "sidebar__name") +
          tag.span(link.lock, class: "sidebar__lock")
      end
    end

    # Hidden from screen readers: the caption is already the link's name. The
    # art is addressed from the root because it lives in `public/` rather than
    # the pipeline, so Propshaft would not find a bare logical path.
    def link_mark(link)
      return tag.span(link.glyph, class: "sidebar__glyph", aria: { hidden: true }) if link.art.blank?

      image_tag link.art, class: "sidebar__art", alt: "", aria: { hidden: true }
    end

    def corner_button(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon, label: label,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "button", panel: panel,
                action: "menu#toggle", menu_panel_param: panel })
    end
  end
end
