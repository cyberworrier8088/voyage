# frozen_string_literal: true

module ApplicationHelper
  include Hours

  Link = Ui::SidebarComponent::Link

  # Locks are display-only: routes stay open regardless, this just gates the UI.
  LOCKS = {
    leaderboard: [ "Get one approved", :approved ]
  }.freeze

  LOCK_KINDS = LOCKS.values.map(&:last).freeze

  # Both conditions answered by one query per request rather than one per link:
  # this runs on every authenticated page through the sidebar.
  def lock_for(page)
    words, kind = LOCKS.fetch(page)
    words unless unlocked_lock_kinds.include?(kind)
  end

  # Memoized on the controller instance, so once per request however many
  # components ask.
  def unlocked_lock_kinds
    @unlocked_lock_kinds ||=
      if signed_in?
        # Symbols: the enum casts on `where`, but pluck hands back raw strings
        # and `LOCKS` keys the answer by symbol.
        LedgerEntry.where(user: current_user, kind: LOCK_KINDS).distinct.pluck(:kind)
                   .map(&:to_sym)
      else
        []
      end
  end

  # `page-column` is required below 74rem: the sidebar goes fixed over the
  # left edge there, and this class pads content out of its way.
  def page_column_classes(width: "max-w-5xl")
    "page-column mx-auto w-full #{width} px-4 pb-24 pt-20 sm:px-8 sm:py-10"
  end

  # No top padding: `mt-auto` holds this to the bottom of a short page.
  def page_footer_classes(width: "max-w-5xl")
    "page-column mx-auto mt-auto w-full #{width} px-4 pb-24 sm:px-8 sm:pb-10"
  end

  def sidebar_links
    return [] unless signed_in?

    links = [
      # Excludes admin_area?/review_area? so Review::ProjectsController and
      # Admin::ProjectsController don't also light this up.
      Link.new(label: "Projects", icon: :folder, href: projects_path,
              active: controller_name == "projects" && !admin_area? && !review_area?),
      Link.new(label: "Shop", icon: :shopping_bag, href: shop_path,
              active: controller_path == "shop"),
      Link.new(label: "Inventory", icon: :archive_box, href: inventory_path,
              active: controller_name == "inventory"),
      Link.new(label: "Leaderboard", icon: :trophy, href: leaderboard_path,
              active: controller_name == "leaderboard", lock: lock_for(:leaderboard))
    ]
    links << Link.new(label: "Admin", icon: :shield, href: admin_root_path,
                    active: admin_area? || review_area?, gated: true) if can_review?
    # Admins reach fulfilment through the panel, so this only shows for
    # fulfillers who aren't also reviewers.
    links << Link.new(label: "Fulfilment", icon: :paper_airplane, href: fulfilment_root_path,
                    active: controller_path.start_with?("fulfilment"),
                    gated: true) if current_user.can_fulfil? && !can_review?
    links
  end

  # Staff pages filtered to what this role can open, excluding the overview
  # itself since that's the page they're already on.
  def admin_links
    links = []
    links << { label: "Review", glyph: "⚖", href: review_root_path } if can_review?
    return links unless admin?

    links + [
      { label: "Unified DB", glyph: "⇈", href: review_unified_reviews_path },
      { label: "Users", glyph: "☗", href: admin_users_path },
      { label: "Fulfilment", glyph: "✈", href: fulfilment_root_path },
      { label: "Projects", glyph: "✉", href: admin_projects_path },
      { label: "Shop", glyph: "◈", href: admin_shop_items_path },
      { label: "Campaigns", glyph: "⚑", href: admin_campaigns_path },
      # Errors requires super_admin server-side too; only show the card if it won't bounce.
      ({ label: "Errors", glyph: "⚠", href: admin_error_reports_path } if current_user.super_admin?),
      { label: "Config", glyph: "⚙", href: admin_config_path }
    ].compact
  end

  # [label, tone] for an exported round's second-pass state.
  def unified_review_state(review)
    return [ "Reverted", :ember ] if review.reverted?
    return [ "Returned", :ember ] if review.open_return
    return [ "Submitted", :verdant ] if review.unified_submitted?

    [ "Awaiting second pass", :brass ]
  end

  def admin_area? = controller_path.start_with?("admin/")

  def review_area? = controller_path.start_with?("review/")

  ROLE_TONES = { reviewer: :arcane, admin: :brass, super_admin: :ember,
                 fulfiller: :verdant }.freeze

  # Plain text (not a link) when the profile is disabled or unnamed, since
  # that page would 404.
  def user_link(user, **options)
    return "Deleted user" if user.blank?
    return user.display_name unless user.profile_visible?

    options[:class] = class_names("text-brass-400 hover:text-brass-500", options[:class])
    link_to user.display_name, profile_path(user.username), **options
  end

  # Nil without a Slack id (seeded/imported accounts can lack one).
  def slack_profile_url(user)
    return nil if user&.slack_id.blank?

    "https://hackclub.slack.com/team/#{user.slack_id}"
  end

  # Nothing for a participant: a badge on every row would say nothing.
  def role_badge(user)
    return if user.nil? || user.role_participant?

    render Ui::BadgeComponent.new(user.role_label, tone: ROLE_TONES.fetch(user.role.to_sym, :neutral))
  end

  def devlog_wait(project)
    waiting = project.devlogs_awaiting_review.count
    return "All updates have been reviewed." if waiting.zero?

    "#{waiting} #{'update'.pluralize(waiting)} waiting for review. " \
      "We can't approve this until they're all checked."
  end

  # `method: :post` because OmniAuth is configured POST-only, and
  # `turbo: false` because the request phase answers with a cross-origin 302
  # that Turbo swallows, leaving a button that appears to do nothing.
  def provider_button_options(provider)
    { href: auth_request_path(provider: provider), method: :post,
      form: { data: { turbo: false } } }
  end

  # The same, for a handshake carrying a field of its own. Splat into
  # `form_with`.
  def provider_form_options(provider)
    { url: auth_request_path(provider: provider), method: :post,
      data: { turbo: false } }
  end

  STATUS_BADGES = {
    "draft" => [ "Draft", :neutral ],
    "submitted" => [ "In review", :brass ],
    "rejected" => [ "Rejected", :ember ],
    "approved" => [ "Approved", :verdant ]
  }.freeze

  def status_badge(project)
    label, tone = STATUS_BADGES.fetch(project.status, [ project.status.humanize, :neutral ])
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  # Type first, then each platform. Nothing at all for a submission from
  # before the question was asked.
  def project_tag_badges(project)
    return if project.project_type.blank?

    badges = [ render(Ui::BadgeComponent.new(project.project_type.humanize,
                                             tone: project.hardware? ? :arcane : :brass)) ]
    badges += project.platform_labels.map { |label| render Ui::BadgeComponent.new(label) }
    safe_join(badges, " ")
  end

  # Internal pages only: outside the review side this is called the integrity
  # check.
  FRAUD_BADGES = {
    "unchecked" => [ "Fraud review: not sent", :neutral ],
    "pending" => [ "Fraud review: pending", :arcane ],
    "passed" => [ "Fraud review: passed", :verdant ],
    "failed" => [ "Fraud review: failed", :ember ]
  }.freeze

  # The trust score rides in the pill once Joe has given one, so the result and
  # how strongly it was held read as one thing.
  def fraud_review_badge(project)
    label, tone = FRAUD_BADGES.fetch(project.integrity_status, [ "Fraud review", :neutral ])
    label = "#{label} (#{project.integrity_trust_score}/10)" if project.integrity_trust_score
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  # Green for approved, red for sent back, amber while it waits. Used to tint
  # the ship tabs in the review sidebar.
  def ship_tone(ship)
    return "waiting" unless ship.decided?

    ship.approved? ? "approved" : "rejected"
  end

  def waiting_for(project)
    project.shipped_at.present? ? time_ago_in_words(project.shipped_at) : "—"
  end

  # Estimated chars/line (not measured via JS) for a 21rem column at text-xs.
  # "Show more" only renders when this estimate says there's a 5th line to reach.
  BLURB_CHARS_PER_LINE = 50
  BLURB_LINES = 4

  def blurb_clamps?(text, per_line: BLURB_CHARS_PER_LINE, lines: BLURB_LINES)
    text.to_s.split("\n", -1).sum { |line| [ (line.length / per_line.to_f).ceil, 1 ].max } > lines
  end

  # --- Sharing -----------------------------------------------------------

  # An unfurler is not on this site and cannot resolve a root-relative path.
  def absolute_url(path)
    return path if path.to_s.start_with?("http://", "https://")

    URI.join(root_url, path).to_s
  end

  # No name, no email, no school: nothing that identifies the person behind
  # the character.
  def profile_description(user)
    parts = [ "#{user.character_class} of #{user.guild}." ]
    parts << "#{pluralize(user.coins, 'coin')} earned"
    parts << "#{pluralize(user.projects.approved.count, 'submission')} approved"
    parts << "#{user.counted_hours} hours counted"

    "#{parts.first} #{parts.drop(1).to_sentence}."
  end

  def hours(seconds) = "#{super}h"

  def short_date(date) = date.present? ? date.to_date.strftime("%-d %b %Y") : "—"
end
