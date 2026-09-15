# frozen_string_literal: true

module Ui
  class SidebarComponent < BaseComponent
    class Link < Data.define(:label, :icon, :href, :active, :gated, :lock)
      def initialize(label:, icon:, href:, active: false, gated: false, lock: nil) = super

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

    def streak_tally = tally("streak", :sun, streak, streak_hint)

    def coin_tally = tally("coins", :coin, coins, coins_hint)

    def gem_tally = tally("gems", :gem, gems, gems_hint)

    def tally(name, glyph, count, sentence)
      id = "account-note-#{name}"

      safe_join([
        tag.button(type: "button", class: "account__#{name} tap-target",
                   title: sentence, aria: { label: sentence, details: id },
                   popovertarget: id,
                   data: { controller: "tally", tally_key_value: name,
                           tally_amount_value: count }) do
          safe_join([ render(IconComponent.new(glyph, class: "account__glyph")),
                      tag.span(number_with_delimiter(count), class: "tally",
                               data: { tally_target: "count" }) ], " ")
        end,
        tag.div(sentence, id: id, popover: true, class: "plate account__note")
      ])
    end

    def coins = @coins ||= current_user.coins

    def gems = @gems ||= current_user.gems

    def latest_project = @latest_project ||= current_user.projects.newest_first.first

    def dev? = Rails.env.development?

    def notes_stamp = settings.patch_notes_published_at&.to_i

    SWITCHES = [
      [ "typing", "Type out dialogue",
        "Off puts each line of onboarding on screen whole.", true ],
      [ "transitions", "Screen transitions",
        "Off drops the wipe and the loading screen between pages.", true ],
      [ "sound", "Sound",
        "A short chime when something you did lands. Off unless you turn it on.", false ],
      [ "chest", "Reward chest",
        "The chest that opens when a review comes back. Off shows the result at once.", true ]
    ].freeze

    PANELS = [
      [ "notes", "!", "Patch notes" ],
      [ "alerts", :bell, "Notifications" ],
      [ "settings", :cog, "Settings" ]
    ].freeze

    def panels = current_user ? PANELS : PANELS.reject { |panel, _, _| panel == "alerts" }

    # Every unread row is shown (up to a cap), since opening the panel marks them all read.
    def notifications
      return [] unless current_user

      @notifications ||= current_user.notifications.newest_first.includes(:subject)
                                     .limit([ 20, [ unread_count, 100 ].min ].max).select(&:showable?)
    end

    def unread_count = @unread_count ||= current_user ? current_user.notifications.unread.count : 0

    def alerts_label
      unread_count.zero? ? "Notifications" : "Notifications, #{helpers.pluralize(unread_count, 'unread')}"
    end

    def alert_lines(note)
      safe_join([
        tag.span(note.title, class: "alerts__title"),
        (tag.span(note.body, class: "alerts__body") if note.body.present?),
        tag.span(helpers.time_ago_in_words(note.created_at) + " ago", class: "alerts__when")
      ].compact)
    end

    def panel(name, label, &block)
      tag.div(class: "plate menu-panel",
              role: "dialog", aria: { label: label },
              data: { menu_target: "panel", panel: name }, hidden: true) do
        tag.p(label, class: "menu-panel__title") +
          tag.div(capture(&block), class: "plate-scroll")
      end
    end

    def link_classes(active = false)
      base = "key sidebar__link lift"
      active ? "#{base} sidebar__link--here" : base
    end

    CAPTION_BREAKS = {
      "Projects" => %w[Pro jects],
      "Leaderboard" => %w[Leader board],
      "Inventory" => %w[Inven tory],
      "Fulfilment" => %w[Fulfil ment]
    }.freeze

    def caption(label)
      parts = CAPTION_BREAKS.fetch(label) { return label }
      safe_join(parts.flat_map { |part| [ tag.wbr, part ] }.drop(1))
    end

    def render_link(link)
      return render_locked_link(link) if link.locked?

      link_to link.href, class: link_classes(link.active),
                        aria: { current: link.active ? "page" : nil },
                        data: { controller: "press" } do
        link_icon(link.icon) + tag.span(caption(link.label), class: "sidebar__name")
      end
    end

    def render_locked_link(link)
      tag.span(class: "#{link_classes} sidebar__link--locked",
               title: link.lock, aria: { label: "#{link.label}. #{link.lock}" }) do
        link_icon(:lock) +
          tag.span(caption(link.label), class: "sidebar__name") +
          tag.span(link.lock, class: "sidebar__lock")
      end
    end

    def link_icon(name)
      render IconComponent.new(name, class: "sidebar__icon")
    end

    def corner_button(label:, panel:, aria_label:)
      render ButtonComponent.new(:secondary, size: :icon,
        aria: { label: aria_label, expanded: false, haspopup: "dialog" },
        data: { menu_target: "button", panel: panel,
                action: "menu#toggle", menu_panel_param: panel }) do
        label.is_a?(Symbol) ? render(IconComponent.new(label, class: "h-6 w-6")) : label
      end
    end
  end
end
