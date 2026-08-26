# frozen_string_literal: true

# Keyed on the OIDC `sub` claim, the only identifier the provider promises is
# stable. Email and name can both change under us.
class User < ApplicationRecord
  include Hours

  # `restrict_with_error` throughout: nothing here is ever permanently deleted,
  # and a cascade is the one path that could erase a submission, a ledger entry
  # or an audit trail without anybody deciding to.
  has_many :projects, dependent: :restrict_with_error
  has_many :hackatime_links, through: :projects
  has_many :ledger_entries, dependent: :restrict_with_error
  has_many :devlogs, dependent: :restrict_with_error
  has_many :badges, dependent: :restrict_with_error
  # Disposable: a cache of what Hackatime already knows.
  has_many :activity_days, -> { order(:on) }, dependent: :destroy, inverse_of: :user
  has_many :admin_actions, as: :target, dependent: :restrict_with_error
  has_many :authored_admin_actions, class_name: "AdminAction", foreign_key: :actor_id,
           dependent: :restrict_with_error, inverse_of: :actor

  has_many :former_usernames, dependent: :restrict_with_error

  # Held coins, not earned ones: see the standing section for the difference.
  has_many :shop_orders, dependent: :restrict_with_error

  # Notes on this person's page, and notes this person left on other pages.
  # Both destroy rather than restrict: a note is somebody's passing sentence,
  # not a record the programme has to keep, and an account that goes should not
  # leave its words behind on a stranger's page.
  has_many :profile_comments, dependent: :destroy
  has_many :authored_profile_comments, class_name: "ProfileComment", foreign_key: :author_id,
           dependent: :destroy, inverse_of: :author

  # Derived art, rebuildable from the row, so replacing it purges the old blob.
  has_one_attached :share_card

  # Held rather than hotlinked: the share card is drawn against a file on disk,
  # and a Slack outage would otherwise blank every face in the app.
  has_one_attached :avatar

  encrypts :hackatime_access_token
  encrypts :hackatime_refresh_token

  validates :hca_id, presence: true, uniqueness: true

  # Folded to lowercase so /u/Aldren and /u/aldren are one page.
  normalizes :username, with: ->(name) { Usernames.normalize(name) }

  validates :username, format: { with: Usernames::FORMAT,
                                 message: "can only use letters, digits, hyphens and underscores, " \
                                          "and has to start with a letter or a digit" },
                       length: { in: Usernames::MIN_LENGTH..Usernames::MAX_LENGTH },
                       uniqueness: true, allow_nil: true
  validate :username_is_not_spoken_for

  # Prefixed so the capability predicates below keep the short names: an
  # exact-match `admin?` from the enum would quietly start excluding super
  # admins from every gate that has always meant "may open the admin area".
  enum :role, { participant: 0, reviewer: 1, admin: 2, super_admin: 3, fulfiller: 4 },
       prefix: :role, validate: true, default: :participant

  scope :admins, -> { where(role: [ :admin, :super_admin ]) }
  scope :reviewers, -> { where(role: [ :reviewer, :admin, :super_admin ]) }

  # Prefixed: unprefixed, `character` would define `User#done?`. 1 is missing
  # on purpose, it was the point-buy step, and dropping the value rather than
  # renumbering left every existing row where it was.
  enum :onboarding_step, { character: 0, first_project: 2, done: 3 },
       prefix: :onboarding, validate: true, default: :character

  # Validated per step: a half-built character is a normal row.
  with_options on: :character_step do
    validates :character_name, presence: true, length: { maximum: 40 }
    validates :character_class, inclusion: { in: Onboarding::CLASS_NAMES }
    validates :portrait, inclusion: { in: Onboarding::PORTRAITS }
  end

  # Not `on:` anything: a guild is never typed by anybody, so a wrong one is a
  # bug, and a bug should not be able to write one on any path.
  validates :guild, inclusion: { in: Onboarding::GUILD_NAMES }, allow_nil: true
  # The one line under the name and the longer piece below it, both capped so
  # a page cannot be turned into a wall of text nobody can scroll past.
  validates :tagline, length: { maximum: 120 }
  validates :bio, length: { maximum: 2000 }

  # Dealt at creation so no row is ever without one. Never re-rolled.
  before_create { self.guild ||= Onboarding.random_guild }

  # Only the stand-in for somebody the Slack bot cannot reach.
  before_create { self.portrait ||= Onboarding::PORTRAITS.sample }

  after_update :record_admin_edit

  # `auth` is an OmniAuth::AuthHash. Custom claims (slack_id,
  # verification_status, ysws_eligible) arrive under `extra.raw_info` because
  # OmniAuth only promotes the standard OIDC claims into `info`.
  def self.from_omniauth(auth)
    hca_id = auth.uid.presence or raise ArgumentError, "Hack Club Auth returned no uid"
    raw = auth.dig(:extra, :raw_info) || {}

    user = find_or_initialize_by(hca_id: hca_id)
    user.email = auth.dig(:info, :email).presence || raw["email"].presence || user.email
    user.name  = auth.dig(:info, :name).presence  || raw["name"].presence  || user.name

    # These three only arrive if the corresponding scopes were granted. A
    # community app may not have them, so leave the old value rather than
    # clobbering it with nil.
    user.slack_id = raw["slack_id"] if raw.key?("slack_id")
    user.verification_status = raw["verification_status"] if raw.key?("verification_status")
    user.ysws_eligible = ActiveModel::Type::Boolean.new.cast(raw["ysws_eligible"]) || false if raw.key?("ysws_eligible")

    # Same rule, and neither is ever rendered outside the admin area: these are
    # minors, and a page carrying a birthday is a different object from one
    # carrying a character.
    user.birthday = birthday_from(raw["birthdate"]) if raw["birthdate"].present?

    # The name as it is spelled on a parcel, which is not the character name
    # and not always the display name either.
    user.first_name = auth.dig(:info, :first_name).presence || raw["given_name"].presence ||
                      user.first_name
    user.last_name = auth.dig(:info, :last_name).presence || raw["family_name"].presence ||
                     user.last_name

    # The whole address and not only its country: the programme's base posts
    # prizes from it. Each part keeps its old value when the claim does not
    # carry it, for the same reason as the three above.
    address = address_from(raw["address"])
    if address.present?
      user.address_line_1 = address[:line_1] || user.address_line_1
      user.address_line_2 = address[:line_2] || user.address_line_2
      user.city = address[:city] || user.city
      user.state = address[:state] || user.state
      user.postal_code = address[:postal_code] || user.postal_code
      user.country = address[:country] || user.country
    end

    # The bootstrap list mints super admins, not admins: the first account
    # to sign in has to be able to appoint the second.
    user.role = :super_admin if user.new_record? && bootstrap_admin?(user)

    user.save!
    user
  end

  # OIDC says `birthdate` is an ISO 8601 date, so it is read as one. `Date.parse`
  # would take "sometime in March" and hand back the first of the month, which is
  # a wrong answer where nothing is the right one. Anything else leaves the column
  # alone rather than raising inside the sign-in callback, where the cost of a bad
  # date is somebody not being able to get in at all.
  def self.birthday_from(value)
    Date.iso8601(value.to_s)
  rescue Date::Error, TypeError
    nil
  end
  private_class_method :birthday_from

  # The OIDC `address` claim is an object with named members. Providers vary on
  # whether it arrives as a hash or as JSON in a string, so both are read and
  # anything else is left as nothing.
  #
  # `street_address` is one member holding the whole street, newline-separated
  # where there are two lines of it, which is how a base with two address
  # fields gets them.
  def self.address_from(value)
    address = value.is_a?(String) ? parsed_json(value) : value
    return nil unless address.is_a?(Hash)

    address = address.with_indifferent_access
    lines = address[:street_address].to_s.split("\n").map(&:strip).reject(&:blank?)

    { line_1: lines.first.presence, line_2: lines[1..]&.join(", ").presence,
      city: address[:locality].presence, state: address[:region].presence,
      postal_code: address[:postal_code].presence, country: address[:country].presence }
      .compact
  end
  private_class_method :address_from

  def self.parsed_json(value)
    JSON.parse(value)
  rescue JSON::ParserError
    nil
  end
  private_class_method :parsed_json

  # Escape hatch: the first admin cannot be promoted through the admin panel,
  # because reaching it requires already being an admin.
  #
  # Two lists, because this app cannot be granted the `email` scope (see
  # HACK_CLUB_OIDC_SCOPES) and the claim may never arrive.
  # `BOOTSTRAP_ADMIN_HCA_IDS` is the fallback that cannot fail: `sub` is the
  # one claim `openid` always carries.
  #
  # Both are matched against provider claims and nothing else, never the front
  # gate's email box, which is unverified text a visitor types.
  def self.bootstrap_admin?(user)
    return true if env_list("BOOTSTRAP_ADMIN_HCA_IDS").include?(user.hca_id.to_s.strip.downcase)
    return false if user.email.blank?

    env_list("BOOTSTRAP_ADMIN_EMAILS").include?(user.email.strip.downcase)
  end

  def self.env_list(name)
    ENV.fetch(name, "").split(",").map { |value| value.strip.downcase }.reject(&:blank?)
  end
  private_class_method :env_list

  # --- Capabilities ------------------------------------------------------

  def admin? = role_admin? || role_super_admin?

  def super_admin? = role_super_admin?

  def can_review? = role_reviewer? || admin?

  # Who can work the fulfilment dashboard: the fulfiller role exists so the
  # person posting prizes can see addresses without being handed the whole
  # admin panel.
  def can_fulfil? = role_fulfiller? || admin?

  # The one power an admin does not have: otherwise the blast radius of one
  # compromised admin account is the whole program.
  def can_assign_roles? = super_admin?

  # Reviewing your own work is not review, and the rule holds for reviewers and
  # admins alike. A super admin is the exception because somebody has to be able
  # to finish a submission nobody else can reach, and on a small programme that
  # is sometimes their own. It costs nothing in the record: the verdict names
  # them as the reviewer either way, so a self-approval is visible as one.
  def can_review_own_work? = super_admin?

  # Somebody who turned 19 during the round. They can still ship what they
  # already had and still spend what they earned; the only thing taken away is
  # starting something new. Set by an admin on Voyage's side and nowhere else:
  # `verification_status` is the identity vault's answer and is never edited
  # here.
  def can_start_projects? = !aged_out?

  # --- Suspension --------------------------------------------------------

  def suspended? = suspended_at.present?

  def suspend! = update_column(:suspended_at, Time.current)

  def unsuspend! = update_column(:suspended_at, nil)

  def role_label = role.humanize

  # Character name first: without the `profile` scope it is often the only name
  # we have. See HACK_CLUB_OIDC_SCOPES.
  def display_name = character_name.presence || name.presence || email.presence || hca_id

  # The legal name, split. Falls back to the halves of `name`, because a base
  # that posts a prize needs two fields and the identity vault does not always
  # send them separately.
  def postal_first_name = first_name.presence || name.to_s.split.first

  def postal_last_name = last_name.presence || name.to_s.split[1..]&.join(" ").presence

  # --- Onboarding --------------------------------------------------------

  def onboarded? = onboarding_done?

  # The column once held a point-buy step that no longer exists in the enum.
  # A row still carrying it (or any value the current flow does not know) goes
  # back to the first step of the walk instead of crashing `advance_onboarding!`
  # arithmetic or looping the step redirect against an integer it can never
  # string-equal.
  def walkable_onboarding_step
    Onboarding::STEPS.include?(onboarding_step) ? onboarding_step : Onboarding::FIRST_STEP
  end

  def character? = character_name.present?

  # Proxied rather than redirected: this address is rendered into a public page
  # and into the share card, and a redirect to a signed URL expires.
  # `only_path`, because this is reached from jobs as well as from requests.
  def portrait_url
    if avatar.attached?
      return Rails.application.routes.url_helpers.rails_storage_proxy_path(avatar, only_path: true)
    end


    Onboarding.portrait_url(portrait.presence || Onboarding::PORTRAITS.first)
  end


  # `done` is not one of `Onboarding::STEPS`, so this no-ops at the end rather
  # than indexing past it.
  def advance_onboarding!
    return if onboarded?

    index = Onboarding::STEPS.index(walkable_onboarding_step)
    update_column(:onboarding_step, self.class.onboarding_steps[Onboarding::STEPS[index + 1] || "done"])

    return unless onboarded?

    # No entry here: onboarding is only finished once the walkthrough has been
    # through, and ToursController writes it.
    # Off the request cycle because choosing a username well means asking Slack.
    AssignUsernameJob.perform_later(user_id: id)
    Notices.welcome(self)
  end

  # --- Standing ----------------------------------------------------------
  #
  # Derived from the ledger on the spot rather than kept in a column: two
  # sources of truth is how a display drifts from an audit trail.
  #
  # Two different questions live here, and they are not the same number:
  #
  #   `coins` is everything ever earned. It is XP: it drives the rank and it
  #   only ever goes up, because the ledger has no negative entries.
  #
  #   `spendable_coins` is what the shop takes off. Spending does not touch
  #   the ledger; it is held by open orders and released when an admin refunds
  #   one. A refund does not un-earn anything either way.

  def coins = LedgerEntry.coins_for(self)

  def spent_coins = shop_orders.where.not(status: :refunded).sum(:total_coins)

  def spendable_coins = coins - spent_coins

  # Gems work the same way and are counted separately: they are not XP, they
  # buy nothing on their own, and no rank is worked out from them. A reviewer
  # ticking "high quality" is the only thing that makes one.
  def gems = LedgerEntry.gems_for(self)

  def spent_gems = shop_orders.where.not(status: :refunded).sum(:total_gems)

  def spendable_gems = gems - spent_gems

  def rank = Keep.rank_for(coins)

  # `[threshold, name]`, or nil at the top of the track, which is a state to
  # draw rather than an edge case.
  def next_rank = Keep.next_rank_for(coins)

  # --- Days and streaks --------------------------------------------------

  def time_zone_or_default = time_zone.presence || "UTC"

  # A UTC day boundary would break a streak at 3am for half the world.
  def today = Time.current.in_time_zone(time_zone_or_default).to_date

  # `where(project: projects)` and not a join, so Project's default scope
  # applies and time on a submission that was taken down does not count.
  def counted_seconds = HackatimeLink.where(project: projects).sum(:counted_seconds)

  def counted_hours = hours(counted_seconds)

  # --- Hackatime ---------------------------------------------------------

  # An expired token counts as disconnected, so the UI prompts a reconnect
  # instead of 401-ing later.
  def hackatime_connected?
    hackatime_access_token.present? && !hackatime_token_expired?
  end

  def hackatime_token_expired?
    hackatime_token_expires_at.present? && hackatime_token_expires_at <= Time.current
  end

  # Their override wins over the program default. Nil means all time counts.
  def counting_start_on
    hackatime_start_on || Setting.current.default_hackatime_start_on
  end

  def inherits_start_date? = hackatime_start_on.nil?

  # --- Notifications -----------------------------------------------------

  # Normalised so an unknown key from a stale form cannot sit in the column
  # silencing nothing.
  def muted_notices = super.to_a.map(&:to_s) & Notice::KEYS

  # Takes the categories still *on*, which is what a checkbox form submits. The
  # column stores the inverse, so a category added later starts switched on for
  # everybody rather than silently muted.
  def keep_notices!(wanted)
    wanted = Array(wanted).map(&:to_s)
    update!(muted_notices: Notice::KEYS - wanted)
  end

  # --- The public profile ------------------------------------------------

  # A page that fails any of these is a 404 rather than a refusal, so the route
  # cannot be used to enumerate who exists.
  def profile_visible? = username.present? && character? && profile_public?

  # The old name is kept forever rather than freed: a name the next person can
  # pick up is a shared link that starts pointing at a stranger.
  def rename!(to)
    previous = username

    transaction do
      self.username = to
      return false unless save

      FormerUsername.create!(user: self, username: previous) if previous.present? && previous != username
    end

    true
  end

  # `share_card_digest` is everything the drawing reads, hashed, so an unfurler
  # hitting this repeatedly costs a string compare.
  #
  # The drawing happens OUTSIDE the row lock on purpose: a subprocess that
  # spawns fonts and canvases must not hold every other write to this user
  # hostage, and the connection pool with it. The cost is that two requests
  # arriving in the same instant may both draw; the second attach lands under
  # the lock and the digest makes everything after it free either way.
  def share_card!
    wanted = ShareCard.digest_for(self)
    return share_card if share_card.attached? && share_card_digest == wanted

    png = ShareCard.new(self).to_png

    with_lock do
      reload
      next share_card if share_card.attached? && share_card_digest == wanted

      share_card.attach(io: StringIO.new(png), filename: "#{username}.png",
                        content_type: "image/png")
      update_column(:share_card_digest, wanted)
    end

    share_card
  end

  def disconnect_hackatime!
    update!(
      hackatime_access_token: nil,
      hackatime_refresh_token: nil,
      hackatime_token_expires_at: nil
    )
  end

  private

  # Not a self-edit: the same form is how an admin fixes their own row, and
  # that is noise in a log that answers "who did this to me". In the model and
  # not the controller so a console session is trailed too.
  def record_admin_edit
    actor = Current.actor
    return if actor.blank? || actor == self

    changes = AdminAction.diff(self, AdminAction::USER_FIELDS)
    return if changes.empty?

    AdminAction.record(actor: actor, target: self, action: "user.updated", changes: changes)
  end

  # Reserved names and names another account has answered to are both taken,
  # but they are different problems, so the reason is said out loud.
  def username_is_not_spoken_for
    return if username.blank? || !username_changed?

    if Usernames.reserved?(username)
      errors.add(:username, "is reserved")
    elsif FormerUsername.where(username: username).where.not(user_id: id).exists?
      errors.add(:username, "has already been used by somebody else")
    end
  end
end
