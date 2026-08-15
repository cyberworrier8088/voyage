# frozen_string_literal: true

module ApplicationHelper
  Key = Ui::RailComponent::Key

  # The painted items, named once because both key lists below reach for the
  # same picture of the same place. The rest have no art drawn yet and fall
  # back to their glyphs on their own.
  ART = {
    submissions: "/submissions.webp",
    inventory: "/inventory.webp",
    leaderboard: "/leaderboard.webp"
  }.freeze

  # What opens each of the three side rooms, as a sentence and as the code that
  # checks it. Written like Badges::CATALOGUE and for the same reason: the
  # words on the seal and the condition behind it have to be next to each other
  # or they drift.
  #
  # Acts, never rank. A key that opens at 200 coins is a wall with a number on
  # it, and the number is the part nobody can plan around. "Ship something" is
  # a thing to go and do.
  #
  # Two of the four are sealed on arrival, and the two that are not are the two
  # that would be lying if they were. Submissions is where the acts that open
  # the others actually happen, and sealing the only door out is how a rail
  # becomes a wall. Skills is the character sheet somebody just spent a scene
  # building, so it is already full the moment they land.
  #
  # A seal is a mark on a checklist and not an authorization: the routes stay
  # open, and a participant who types /inventory gets the inventory. Progression
  # is never allowed to gate functionality, so the sealed key is the app saying
  # "there is nothing in here yet, and here is what puts something in it".
  SEALS = {
    inventory: [ "Ship something first",
                 ->(user) { Award.exists?(user: user, kind: :shipped) } ],
    leaderboard: [ "Get one approved",
                   ->(user) { Award.exists?(user: user, kind: :approved) } ]
  }.freeze

  # Nil when the room is open, which is what `Key#sealed?` reads.
  def seal_for(room)
    words, unlocked = SEALS.fetch(room)
    words unless unlocked.call(current_user)
  end

  def rail_keys
    return [] unless signed_in?

    keys = [
      Key.new(label: "Submissions", glyph: "✉", art: ART[:submissions], href: projects_path,
              active: controller_name == "projects" && !admin_area?),
      Key.new(label: "Inventory", glyph: "☰", art: ART[:inventory], href: inventory_path,
              active: controller_name == "inventory", seal: seal_for(:inventory)),
      Key.new(label: "Skills", glyph: "✦", href: skills_path,
              active: controller_name == "skills"),
      Key.new(label: "Standings", glyph: "♛", art: ART[:leaderboard], href: leaderboard_path,
              active: controller_name == "leaderboard", seal: seal_for(:leaderboard))
    ]
    # Below the rule: rooms you are only in because of what your account is.
    # `gated:` is what draws that line, as a rule and as a second landmark.
    keys << Key.new(label: "Review", glyph: "⚖", href: review_root_path,
                    active: review_area?, gated: true) if can_review?
    keys << Key.new(label: "Admin", glyph: "♜", href: admin_root_path, gated: true) if admin?
    keys
  end

  # Inside the admin area the rail swaps its destinations for that area's own.
  # Nothing is `gated:` here: with every key gated there is nothing on the
  # other side of the rule to separate them from.
  def admin_rail_keys
    [
      Key.new(label: "Overview", glyph: "♜", href: admin_root_path,
              active: controller_name == "dashboard"),
      Key.new(label: "Users", glyph: "☗", href: admin_users_path,
              active: controller_name == "users"),
      Key.new(label: "Submissions", glyph: "✉", art: ART[:submissions], href: admin_projects_path,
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

  # Everything a button that kicks off an OmniAuth request phase needs.
  #
  #   `method: :post`, because OmniAuth is configured POST-only (see
  #   config/initializers/omniauth.rb) so these cannot be plain links.
  #
  #   `turbo: false`, because the request phase answers with a cross-origin
  #   302, which fetch cannot hand back to the page: Turbo swallows it and the
  #   button appears to do nothing. Without this, sign-in is broken.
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

  # In the words the participant sees. "Sent back" rather than "rejected": the
  # state is the work being in their hands again.
  STATUS_BADGES = {
    "draft" => [ "Draft", :neutral ],
    "submitted" => [ "In review", :brass ],
    "rejected" => [ "Sent back", :ember ],
    "approved" => [ "Approved", :verdant ]
  }.freeze

  # What a status change is worth as a moment, for `impact_controller`.
  #
  # It lands on the page you read *after* it happened rather than on the button
  # that caused it: the ship button opens a confirm dialog, so celebrating the
  # click would celebrate a hand-in that has not happened yet and would still
  # fire if you backed out.
  #
  # A rejection is deliberately absent. Sending work back is the moment most
  # likely to end somebody's participation, and there is no tier of shake that
  # improves it.
  LANDING_TIERS = { "submitted" => 2, "approved" => 3 }.freeze

  def landing_data(project)
    tier = LANDING_TIERS[project.status]
    return {} if tier.nil?
    # A ceremony on the same page owns the moment and plays its own strike on
    # its own beat. Two things firing on connect is two shakes and two chimes
    # a fifth of a second apart, which reads as a bug rather than as weight.
    return {} if Ceremony.for(project)

    { data: { controller: "impact", impact_tier_value: tier,
              impact_on_connect_value: true,
              # Once per tab. Reading that you were approved is news the first
              # time and furniture the fifth.
              impact_once_value: "project-#{project.id}-#{project.status}" } }
  end

  def status_badge(project)
    label, tone = STATUS_BADGES.fetch(project.status, [ project.status.humanize, :neutral ])
    render Ui::BadgeComponent.new(label, tone: tone)
  end

  def waiting_for(project)
    project.shipped_at.present? ? "#{time_ago_in_words(project.shipped_at)}" : "—"
  end

  # --- Sharing -----------------------------------------------------------

  # A path an unfurler can fetch. Everything under public/ and everything the
  # asset pipeline writes is root-relative, and a preview card is drawn by
  # something that is not on this site and cannot resolve one.
  def absolute_url(path)
    return path if path.to_s.start_with?("http://", "https://")

    URI.join(root_url, path).to_s
  end

  # What a chat window shows under the title. In-world and about the work, the
  # same as the page itself: no name, no email, no school, nothing that would
  # identify the person behind the character.
  def profile_description(user)
    parts = [ "#{user.character_class} of #{user.guild}." ]
    parts << "#{pluralize(user.coins, 'coin')} earned"
    parts << "#{pluralize(user.projects.approved.count, 'submission')} approved"
    parts << "#{user.counted_hours} hours counted"

    "#{parts.first} #{parts.drop(1).to_sentence}."
  end

  def hours(seconds) = "#{(seconds.to_i / 3600.0).round(1)}h"

  def short_date(date) = date.present? ? date.to_date.strftime("%-d %b %Y") : "—"
end
