# frozen_string_literal: true

module ApplicationHelper
  include Hours

  Link = Ui::SidebarComponent::Link

  # The links with art drawn. The rest fall back to their glyphs.
  ART = {
    submissions: "/submissions.webp",
    inventory: "/inventory.webp",
    leaderboard: "/leaderboard.webp"
  }.freeze

  # The words on a lock and the condition behind it, next to each other so they
  # cannot drift. Acts, never rank: "ship something" is a thing to go and do,
  # and a number is not.
  #
  # A lock is a mark on a checklist and never an authorization: the routes stay
  # open, and somebody who types /leaderboard gets the leaderboard. Progression
  # is never allowed to gate functionality.
  #
  # Inventory is not in here. The badge grid draws every badge that exists,
  # held or not, so a newcomer opening it sees what there is to earn -- which
  # is the one page worth reaching before you have done anything.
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

  # The page column, in one place, because there are two layouts and they were
  # drifting apart.
  #
  # `page-column` is the class the sidebar lane hangs off: below 74rem the
  # sidebar is fixed over the left edge of the window, and the stylesheet pads
  # this element out of its way. The admin layout did not have the class or the
  # same padding, so every panel page sat closer to the edges than the rest of
  # the app and slid under the sidebar links on any window narrower than a desk.
  #
  # Only the width differs, and it differs on purpose: the panel is tables.
  def page_column_classes(width: "max-w-5xl")
    "page-column mx-auto w-full #{width} px-4 pb-24 pt-20 sm:px-8 sm:py-10"
  end

  # The same column for the strip under it. No top padding: it sits against
  # whatever the page ended with, and `mt-auto` is what holds it to the bottom
  # of a short page.
  def page_footer_classes(width: "max-w-5xl")
    "page-column mx-auto mt-auto w-full #{width} px-4 pb-24 sm:px-8 sm:pb-10"
  end

  def sidebar_links
    return [] unless signed_in?

    links = [
      # Not on the staff side of the app: Review::ProjectsController and
      # Admin::ProjectsController are both "projects" too, and they are behind
      # the Admin link rather than this one.
      Link.new(label: "Projects", glyph: "✉", art: ART[:submissions], href: projects_path,
              active: controller_name == "projects" && !admin_area? && !review_area?),
      Link.new(label: "Shop", glyph: "◈", href: shop_path,
              active: controller_path == "shop"),
      Link.new(label: "Inventory", glyph: "☰", art: ART[:inventory], href: inventory_path,
              active: controller_name == "inventory"),
      Link.new(label: "Leaderboard", glyph: "♛", art: ART[:leaderboard], href: leaderboard_path,
              active: controller_name == "leaderboard", lock: lock_for(:leaderboard))
    ]
    # `gated:` draws the rule: the one page you can only open because of your
    # role. Everything staff-only is behind it rather than beside it, so the
    # sidebar is the same list of places on every page.
    links << Link.new(label: "Admin", glyph: "♜", href: admin_root_path,
                    active: admin_area? || review_area?, gated: true) if can_review?
    # The fulfiller's one staff page. Admins reach it through the panel
    # instead, so the sidebar never carries two staff doors at once.
    links << Link.new(label: "Fulfilment", glyph: "✈", href: fulfilment_root_path,
                    active: controller_path.start_with?("fulfilment"),
                    gated: true) if current_user.can_fulfil? && !can_review?
    links
  end

  # The links to the other staff pages, drawn on /admin and filtered to the
  # ones this role can open. Names only: a caption under "Users" saying it is
  # the users is a caption nobody reads. The overview itself is not in the
  # list, because it is the page they are on.
  def admin_links
    links = []
    links << { label: "Review", glyph: "⚖", href: review_root_path } if can_review?
    return links unless admin?

    links + [
      { label: "Users", glyph: "☗", href: admin_users_path },
      { label: "Fulfilment", glyph: "✈", href: fulfilment_root_path },
      { label: "Projects", glyph: "✉", href: admin_projects_path },
      { label: "Shop", glyph: "◈", href: admin_shop_items_path },
      # The error board redirects anyone below super admin away, and a card
      # that bounces is worse than no card.
      ({ label: "Errors", glyph: "⚠", href: admin_error_reports_path } if current_user.super_admin?),
      { label: "Config", glyph: "⚙", href: admin_config_path }
    ].compact
  end

  def admin_area? = controller_path.start_with?("admin/")

  def review_area? = controller_path.start_with?("review/")

  ROLE_TONES = { reviewer: :arcane, admin: :brass, super_admin: :ember,
                 fulfiller: :verdant }.freeze

  # A person's name, linked to their page wherever they have one.
  #
  # Names appear all over the app, on timelines, on submissions, on the review
  # panel, and every one of them is somebody a reader may want to look up. A
  # page that is switched off or never named answers 404, so those names stay
  # plain text rather than becoming a link that goes nowhere.
  def user_link(user, **options)
    return "Deleted user" if user.blank?
    return user.display_name unless user.profile_visible?

    options[:class] = class_names("text-brass-400 hover:text-brass-500", options[:class])
    link_to user.display_name, profile_path(user.username), **options
  end

  # Their Slack, for anybody who wants to say something to them somewhere the
  # page cannot. Nil without a Slack id, which a seeded or imported account can
  # be missing, so the link is never drawn pointing at nobody.
  def slack_profile_url(user)
    return nil if user&.slack_id.blank?

    "https://hackclub.slack.com/team/#{user.slack_id}"
  end

  # Nothing for a participant: a badge on every row would say nothing.
  def role_badge(user)
    return if user.nil? || user.role_participant?

    render Ui::BadgeComponent.new(user.role_label, tone: ROLE_TONES.fetch(user.role.to_sym, :neutral))
  end

  # What the Reviews panel says under its heading. The count of unanswered
  # devlogs is the one number standing between a reviewer and a verdict, and it
  # was the subtitle of the devlog panel before the answers moved onto the rows
  # in here.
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

  # "Rejected" and not a softer word for it. A euphemism on the badge and
  # "rejected" in the notification is two names for one act, and the participant
  # is the one who has to work out they are the same thing.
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

  # The review sidebar clamps a blurb to four lines and offers to open it. A
  # "Show more" that opens onto nothing is worse than no affordance at all, so
  # the toggle is only rendered when there is a fifth line to reach.
  #
  # The column is 21rem wide with p-4 either side, which at text-xs fits around
  # fifty characters a line. Estimated, not measured: the alternative is asking
  # the browser, and being one line out on a proportional font costs less than
  # the JavaScript would. Newlines count for themselves — the blurb renders
  # with whitespace-pre-line.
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
