# frozen_string_literal: true

module ApplicationHelper
  Key = Ui::RailComponent::Key

  # Everywhere the rail can take you, in the order it draws them. A list of
  # destinations is not markup, so it lives here rather than in the layout: the
  # view should not be the place a seventh one gets added.
  #
  # It used to be two lists — the signpost's plates and the overview's three
  # floating keys — because those were two different pieces of furniture on
  # opposite edges of the screen. One rail means one list.
  #
  # Glyphs rather than artwork: the app has no icon set and is not about to
  # grow one, and a glyph with its name written under it does not need to carry
  # the meaning on its own.
  def rail_keys
    return [] unless signed_in?

    keys = [
      Key.new(label: "Submissions", glyph: "✉", href: projects_path,
              active: controller_name == "projects" && !admin_area?),
      Key.new(label: "Inventory", glyph: "☰", href: inventory_path,
              active: controller_name == "inventory"),
      Key.new(label: "Skills", glyph: "✦", href: skills_path,
              active: controller_name == "skills"),
      Key.new(label: "Leaderboard", glyph: "♛", href: leaderboard_path,
              active: controller_name == "leaderboard")
    ]
    # Everything above is the same for everybody signed in. Everything below is
    # a room you are only in because of what your account is, and `gated:` is
    # what makes the rail draw the line — literally, as a rule across the
    # column, and structurally, as a second landmark with its own name so the
    # separation is not only a visual one.
    #
    # Reviewers who are not admins get the review queue and nothing else, so
    # the key has to stand on its own rather than hang off the admin area.
    keys << Key.new(label: "Review", glyph: "⚖", href: review_root_path,
                    active: review_area?, gated: true) if can_review?
    keys << Key.new(label: "Admin", glyph: "♜", href: admin_root_path, gated: true) if admin?
    keys
  end

  # Inside the admin area the rail swaps its destinations for that area's own,
  # so the admin panel is navigable without going back out through the hall.
  # The way back is the wordmark key, which the rail draws above all of these.
  #
  # None of these is marked `gated:` even though every one of them is: the rule
  # separates the rooms you are in by role from the rooms everybody shares, and
  # in here there is nothing on the other side of it to separate them from.
  def admin_rail_keys
    [
      Key.new(label: "Overview", glyph: "♜", href: admin_root_path,
              active: controller_name == "dashboard"),
      Key.new(label: "Users", glyph: "☗", href: admin_users_path,
              active: controller_name == "users"),
      Key.new(label: "Submissions", glyph: "✉", href: admin_projects_path,
              active: controller_name == "projects" && admin_area?),
      Key.new(label: "Review", glyph: "⚖", href: review_root_path, active: review_area?)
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
