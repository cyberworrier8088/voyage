# frozen_string_literal: true

module ApplicationHelper
  include Hours

  Link = Ui::SidebarComponent::Link

  # Locks are display-only: routes stay open regardless, this just gates the UI.
  LOCKS = {
    leaderboard: [ "Get one approved", :approved ]
  }.freeze

  LOCK_KINDS = LOCKS.values.map(&:last).freeze

  def lock_for(page)
    words, kind = LOCKS.fetch(page)
    words unless unlocked_lock_kinds.include?(kind)
  end

  def unlocked_lock_kinds
    @unlocked_lock_kinds ||=
      if signed_in?
        LedgerEntry.where(user: current_user, kind: LOCK_KINDS).distinct.pluck(:kind)
                   .map(&:to_sym)
      else
        []
      end
  end

  def page_column_classes(width: "max-w-7xl")
    "page-column w-full #{width}"
  end
  def sidebar_links
    return [] unless signed_in?

    links = [
      Link.new(label: "Projects", icon: :folder, href: projects_path,
              active: controller_name == "projects" && !admin_area? && !review_area?),
      Link.new(label: "Feed", icon: :newspaper, href: feed_path,
              active: controller_name == "feed"),
      Link.new(label: "Shop", icon: :shopping_bag, href: shop_path,
              active: controller_path == "shop"),
      Link.new(label: "Inventory", icon: :archive_box, href: inventory_path,
              active: controller_name == "inventory"),
      Link.new(label: "Leaderboard", icon: :trophy, href: leaderboard_path,
              active: controller_name == "leaderboard", lock: lock_for(:leaderboard)),
      Link.new(label: "Docs", icon: :book_open, href: docs_path,
              active: controller_name == "docs" && !admin_area?)
    ]
    links << Link.new(label: "Admin", icon: :shield, href: admin_root_path,
                    active: admin_area? || review_area?, gated: true) if can_review?
    links << Link.new(label: "Fulfilment", icon: :paper_airplane, href: fulfilment_root_path,
                    active: controller_path.start_with?("fulfilment"),
                    gated: true) if current_user.can_fulfil? && !can_review?
    links
  end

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
      { label: "Docs", glyph: "☰", href: admin_docs_path },
      ({ label: "Errors", glyph: "⚠", href: admin_error_reports_path } if current_user.super_admin?),
      { label: "Config", glyph: "⚙", href: admin_config_path }
    ].compact
  end

  def unified_review_state(review)
    return [ "Reverted", :red ] if review.reverted?
    return [ "Returned", :red ] if review.open_return
    return [ "Submitted", :green ] if review.unified_submitted?

    [ "Awaiting second pass", :gold ]
  end

  def admin_area? = controller_path.start_with?("admin/")

  def review_area? = controller_path.start_with?("review/")

  ROLE_TONES = { reviewer: :grape, admin: :gold, super_admin: :red,
                 fulfiller: :green }.freeze

  def user_link(user, **options)
    return "Deleted user" if user.blank?
    return user.display_name unless user.profile_visible?

    options[:class] = class_names("link", options[:class])
    link_to user.display_name, profile_path(user.username), **options
  end

  def profile_host = Rails.application.config.app_url.sub(%r{\Ahttps?://}, "")

  def slack_profile_url(user)
    return nil if user&.slack_id.blank?

    "https://hackclub.slack.com/team/#{user.slack_id}"
  end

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

  def provider_button_options(provider)
    { href: auth_request_path(provider: provider), method: :post,
      form: { data: { turbo: false } } }
  end

  def provider_form_options(provider)
    { url: auth_request_path(provider: provider), method: :post,
      data: { turbo: false } }
  end

  STATUS_BADGES = {
    "draft" => [ "Draft", :neutral ],
    "submitted" => [ "In review", :gold ],
    "rejected" => [ "Rejected", :red ],
    "approved" => [ "Approved", :green ]
  }.freeze

  def status_badge(project)
    label, tone = STATUS_BADGES.fetch(project.status, [ project.status.humanize, :neutral ])
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  def project_tag_badges(project)
    return if project.project_type.blank?

    badges = [ render(Ui::BadgeComponent.new(project.project_type.humanize,
                                             tone: project.hardware? ? :grape : :gold)) ]
    badges += project.platform_labels.map { |label| render Ui::BadgeComponent.new(label) }
    safe_join(badges, " ")
  end

  FRAUD_BADGES = {
    "unchecked" => [ "Fraud review: not sent", :neutral ],
    "pending" => [ "Fraud review: pending", :grape ],
    "passed" => [ "Fraud review: passed", :green ],
    "failed" => [ "Fraud review: failed", :red ]
  }.freeze

  def fraud_review_badge(project)
    label, tone = FRAUD_BADGES.fetch(project.integrity_status, [ "Fraud review", :neutral ])
    label = "#{label} (#{project.integrity_trust_score}/10)" if project.integrity_trust_score
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  def ship_tone(ship)
    return "waiting" unless ship.decided?

    ship.approved? ? "approved" : "rejected"
  end

  def waiting_for(project)
    project.shipped_at.present? ? time_ago_in_words(project.shipped_at) : "—"
  end

  BLURB_CHARS_PER_LINE = 50
  BLURB_LINES = 4

  def blurb_clamps?(text, per_line: BLURB_CHARS_PER_LINE, lines: BLURB_LINES)
    text.to_s.split("\n", -1).sum { |line| [ (line.length / per_line.to_f).ceil, 1 ].max } > lines
  end

  def absolute_url(path)
    return path if path.to_s.start_with?("http://", "https://")

    URI.join(root_url, path).to_s
  end

  # No name, no email, no school: nothing that identifies the person behind the character.
  def profile_description(user)
    parts = [ "#{user.character_class} of #{user.guild}." ]
    parts << "#{pluralize(user.coins, 'coin')} earned"
    parts << "#{pluralize(user.projects.approved.count, 'submission')} approved"
    parts << "#{user.counted_hours} hours counted"

    "#{parts.first} #{parts.drop(1).to_sentence}."
  end

  def hours(seconds) = "#{super}h"

  def short_date(date) = date.present? ? date.to_date.strftime("%-d %b %Y") : "—"

  def page_footer_classes(width: "max-w-7xl")
    "page-column page-column--footer mt-auto w-full #{width}"
  end
end
