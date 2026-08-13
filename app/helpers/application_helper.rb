# frozen_string_literal: true

module ApplicationHelper
  RailKey = Struct.new(:label, :glyph, :href, keyword_init: true)

  # The rail down the side of the signed-in overview. Here beside
  # `main_nav_links` for the same reason that one is here: a list of
  # destinations is not markup, and the view should not be the place a fourth
  # one gets added.
  #
  # Glyphs rather than artwork, like the keys in the title bar — the app has
  # no icon set and is not about to grow one for three placeholders.
  def rail_keys
    [
      RailKey.new(label: "Inventory", glyph: "☰", href: inventory_path),
      RailKey.new(label: "Skills", glyph: "✦", href: skills_path),
      RailKey.new(label: "Leaderboard", glyph: "♛", href: leaderboard_path)
    ]
  end

  def main_nav_links
    return [] unless signed_in?

    links = [
      Ui::NavComponent::Link.new(label: "Submissions", href: projects_path,
                                 active: controller_name == "projects" && !admin_area?)
    ]
    # Reviewers who are not admins get the review panel and nothing else, so
    # the link has to stand on its own rather than hang off the Court.
    if can_review?
      links << Ui::NavComponent::Link.new(label: "Review", href: review_root_path,
                                          active: review_area?)
    end
    if admin?
      links << Ui::NavComponent::Link.new(label: "Court", href: admin_root_path, active: false)
    end
    links
  end

  def admin_nav_links
    [
      Ui::NavComponent::Link.new(label: "Overview", href: admin_root_path,
                                 active: controller_name == "dashboard"),
      Ui::NavComponent::Link.new(label: "Users", href: admin_users_path,
                                 active: controller_name == "users"),
      Ui::NavComponent::Link.new(label: "Submissions", href: admin_projects_path,
                                 active: controller_name == "projects" && admin_area?),
      Ui::NavComponent::Link.new(label: "Review", href: review_root_path,
                                 active: review_area?)
    ]
  end

  def admin_area? = controller_path.start_with?("admin/")

  def review_area? = controller_path.start_with?("review/")

  # Warmer as the role gets more dangerous, so a list of users can be scanned
  # for the accounts that matter without reading a word.
  ROLE_TONES = { reviewer: :arcane, admin: :brass, super_admin: :ember }.freeze

  # Nothing for a participant: that is the default state of the world, and a
  # badge on every row in the table would say nothing.
  def role_badge(user)
    return if user.nil? || user.role_participant?

    render Ui::BadgeComponent.new(user.role_label, tone: ROLE_TONES.fetch(user.role.to_sym, :neutral))
  end

  # From thirdrail: render a block only for admins. Handy for slipping a
  # moderator-only control into a participant-facing view.
  def admin_tool(**options, &block)
    return unless current_user&.admin?

    tag.div(class: token_list("admin-tool", options.delete(:class)), **options, &block)
  end

  # Everything a button that kicks off an OmniAuth request phase needs. There
  # are three of them (Hack Club sign-in, and Hackatime in two places) and all
  # three need the same two unobvious things, so the reasons live here once
  # rather than in each view:
  #
  #   `method: :post`, because OmniAuth is configured POST-only (see
  #   config/initializers/omniauth.rb) so these cannot be plain links.
  #
  #   `turbo: false`, because the request phase answers with a 302 to the
  #   provider's own origin. Turbo submits forms over fetch, and fetch cannot
  #   hand a cross-origin redirect back to the page, so Turbo swallows the
  #   response and the button appears to do nothing whatsoever. Switching Turbo
  #   off puts the submission back on the browser, which follows it fine. This
  #   is not optional decoration: without it, sign-in is simply broken.
  def provider_button_options(provider)
    { href: auth_request_path(provider: provider), method: :post,
      form: { data: { turbo: false } } }
  end

  # The same contract for a handshake that carries a field of its own, rather
  # than being a bare button. Splat it into `form_with`.
  def provider_form_options(provider)
    { url: auth_request_path(provider: provider), method: :post,
      data: { turbo: false } }
  end

  # Where a submission stands, in the words the participant sees. "Sent back"
  # rather than "rejected": the state is the work being in their hands again,
  # and the reviewer's reason is right underneath it.
  STATUS_BADGES = {
    "draft" => [ "Draft", :neutral ],
    "submitted" => [ "In review", :brass ],
    "rejected" => [ "Sent back", :ember ],
    "approved" => [ "Approved", :verdant ]
  }.freeze

  def status_badge(project)
    label, tone = STATUS_BADGES.fetch(project.status, [ project.status.humanize, :neutral ])
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  # How long a submission has been waiting, for the queue. Reviewers work the
  # top of the list, so this is the number that decides what to open next.
  def waiting_for(project)
    project.shipped_at.present? ? "#{time_ago_in_words(project.shipped_at)}" : "—"
  end

  def hours(seconds) = "#{(seconds.to_i / 3600.0).round(1)}h"

  def short_date(date) = date.present? ? date.to_date.strftime("%-d %b %Y") : "—"
end
