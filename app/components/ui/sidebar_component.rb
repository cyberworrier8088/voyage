# frozen_string_literal: true

module Ui
  # Sidebar, menu bar and account pill. One component/Stimulus scope so
  # `menu_controller.js` can close one panel when another opens.
  class SidebarComponent < BaseComponent
    # `gated` marks staff-only links, drawn below a rule. `glyph` stays
    # required as a fallback for when `art` is set but the image 404s.
    # `lock` is a sentence describing what unlocks the link; locked links
    # still render (sidebar size doesn't change once a link unlocks).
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

    # AssignUsernameJob picks a username asynchronously; falls back to
    # display_name for the brief window before it runs.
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

    # Not links — streak and coins have no single page to send you to.
    def streak = @streak ||= current_user.streak_days

    def freezes = @freezes ||= current_user.streak_freezes

    def streak_hint
      minutes = (settings.streak_threshold_seconds / 60.0).round
      "#{helpers.pluralize(streak, 'day')} streak. Track #{helpers.pluralize(minutes, 'minute')} " \
        "in a day to keep it going. Today still counts until midnight. #{freeze_hint}"
    end

    def freeze_hint
      return "No freezes left. The next missed day will break your streak." if freezes.zero?

      "You have #{helpers.pluralize(freezes, 'freeze')}. " \
        "Each one saves your streak if you miss a day."
    end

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

    # `title` alone doesn't work on phones (no hover), so the button also
    # opens a native popover with the same text — no JS needed for that part.
    # `aria-label` carries the real figure; the digits inside `count`'s span
    # are animated up by tally_controller and not what a screen reader reads.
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

    # Keys and defaults must match app/javascript/settings.js — state lives in
    # localStorage, nothing server-side reads it.
    SWITCHES = [
      [ "hearth", "Animate the hearth",
        "Off leaves the fire on the home page but stops it moving.", true ],
      [ "typing", "Type out dialogue",
        "Off puts each line of onboarding on screen whole.", true ],
      [ "transitions", "Screen transitions",
        "Off drops the wipe and the loading screen between pages.", true ],
      # Defaults off — see DEFAULT_OFF in settings.js.
      [ "sound", "Sound",
        "A short chime when something you did lands. Off unless you turn it on.", false ]
    ].freeze

    PANELS = [
      [ "notes", "!", "Patch notes" ],
      [ "help", "?", "How it works" ],
      [ "settings", "⚙", "Settings" ]
    ].freeze

    # `label` doubles as the visible heading and the aria-label, kept in sync
    # by construction. Body scrolls in its own pane, separate from the
    # heading, because `.card`'s background is an absolutely positioned layer
    # that would scroll out from under the heading otherwise.
    def panel(name, label, &block)
      tag.div(class: "card menu-panel absolute right-0 top-[3.25rem] p-5",
              role: "dialog", aria: { label: label },
              data: { menu_target: "panel", panel: name }, hidden: true) do
        tag.p(label, class: "mb-3 font-display text-lg text-brass-400") +
          tag.div(capture(&block), class: "card-scroll")
      end
    end

    # `art` links skip the `.card` class, so they keep the normal focus
    # outline instead of `.card.lift:focus-visible`'s (which suppresses it
    # because `.card`'s clip-path would otherwise clip the outline).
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

    # `span`, not a disabled link: nowhere to go, so out of tab order. No
    # `art` shown either — a greyed-out image reads as broken, not locked.
    def render_locked_link(link)
      tag.span(class: "#{link_classes} sidebar__link--locked",
               title: link.lock, aria: { label: "#{link.label}. #{link.lock}" }) do
        tag.span("✧", class: "sidebar__glyph", aria: { hidden: true }) +
          tag.span(link.label, class: "sidebar__name") +
          tag.span(link.lock, class: "sidebar__lock")
      end
    end

    # `link.art` is a root-relative path (lives in `public/`, not the asset
    # pipeline), so it isn't a Propshaft logical path.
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
