# frozen_string_literal: true

# Keyed on the OIDC `sub` claim — the only identifier the provider promises
# stable. Email and name can both change under us.
class User < ApplicationRecord
  include Hours

  # restrict_with_error throughout: nothing here is ever hard-deleted, and a
  # cascade could otherwise erase a submission, ledger entry, or audit trail.
  has_many :projects, dependent: :restrict_with_error
  has_many :hackatime_links, through: :projects
  has_many :ledger_entries, dependent: :restrict_with_error
  has_many :devlogs, dependent: :restrict_with_error
  has_many :badges, dependent: :restrict_with_error
  # Disposable cache of Hackatime data.
  has_many :activity_days, -> { order(:on) }, dependent: :destroy, inverse_of: :user
  has_many :admin_actions, as: :target, dependent: :restrict_with_error
  has_many :authored_admin_actions, class_name: "AdminAction", foreign_key: :actor_id,
           dependent: :restrict_with_error, inverse_of: :actor

  has_many :former_usernames, dependent: :restrict_with_error

  # Held coins, not earned ones — see the Standing section below.
  has_many :shop_orders, dependent: :restrict_with_error

  # destroy, not restrict: comments aren't records worth keeping, and a
  # deleted account shouldn't leave words on a stranger's page.
  has_many :campaign_enrollments, dependent: :destroy
  has_many :follows, dependent: :destroy
  has_many :follower_follows, class_name: "Follow", as: :followable, dependent: :destroy

  has_many :profile_comments, dependent: :destroy
  has_many :authored_project_comments, class_name: "ProjectComment", foreign_key: :author_id,
           dependent: :destroy, inverse_of: :author
  has_many :authored_profile_comments, class_name: "ProfileComment", foreign_key: :author_id,
           dependent: :destroy, inverse_of: :author

  # Rebuildable from the row, so replacing it purges the old blob.
  has_one_attached :share_card

  # Stored, not hotlinked: the share card renders against a local file, so a
  # Slack outage can't blank every face in the app.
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
  validates :username, presence: true, on: :character_step
  validate :username_is_not_spoken_for

  # Prefixed so `admin?` below stays custom-defined (super_admin should also
  # pass "may open the admin area" checks, which an auto-generated exact
  # match wouldn't give).
  enum :role, { participant: 0, reviewer: 1, admin: 2, super_admin: 3, fulfiller: 4 },
       prefix: :role, validate: true, default: :participant

  scope :admins, -> { where(role: [ :admin, :super_admin ]) }
  scope :reviewers, -> { where(role: [ :reviewer, :admin, :super_admin ]) }

  # Prefixed to avoid `done?` colliding elsewhere. 1 is intentionally missing
  # (the removed point-buy step) — dropped rather than renumbered to leave
  # existing rows valid.
  enum :onboarding_step, { character: 0, first_project: 2, done: 3 },
       prefix: :onboarding, validate: true, default: :character

  # Validated per step: a half-built character is a normal row.
  with_options on: :character_step do
    validates :character_class, inclusion: { in: Onboarding::CLASS_NAMES }
    validates :portrait, inclusion: { in: Onboarding::PORTRAITS }
  end

  # No `on:` — guild is never user-typed, so an invalid value is always a bug.
  validates :guild, inclusion: { in: Onboarding::GUILD_NAMES }, allow_nil: true
  validates :tagline, length: { maximum: 120 }
  validates :bio, length: { maximum: 2000 }

  before_create { self.guild ||= Onboarding.random_guild }

  # Fallback portrait for whoever the Slack bot can't reach.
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

    # Only arrive if the scope was granted, so `key?` (not blank?) guards
    # against clobbering an existing value with nil.
    user.slack_id = raw["slack_id"] if raw.key?("slack_id")
    user.verification_status = raw["verification_status"] if raw.key?("verification_status")
    user.ysws_eligible = ActiveModel::Type::Boolean.new.cast(raw["ysws_eligible"]) || false if raw.key?("ysws_eligible")

    # Never rendered outside the admin area — participants are minors.
    user.birthday = birthday_from(raw["birthdate"]) if raw["birthdate"].present?

    # Legal/shipping name — not the character name or display name.
    user.first_name = auth.dig(:info, :first_name).presence || raw["given_name"].presence ||
                      user.first_name
    user.last_name = auth.dig(:info, :last_name).presence || raw["family_name"].presence ||
                     user.last_name

    # Full postal address, used to ship prizes. Same key?-style guard as above.
    address = address_from(raw["address"])
    if address.present?
      user.address_line_1 = address[:line_1] || user.address_line_1
      user.address_line_2 = address[:line_2] || user.address_line_2
      user.city = address[:city] || user.city
      user.state = address[:state] || user.state
      user.postal_code = address[:postal_code] || user.postal_code
      user.country = address[:country] || user.country
    end

    # Bootstrap grants super_admin, not admin: the first account needs to be
    # able to appoint the second.
    user.role = :super_admin if user.new_record? && bootstrap_admin?(user)

    user.save!
    user
  end

  # Date.iso8601, not Date.parse: OIDC birthdate is strict ISO 8601, and
  # Date.parse would silently guess a wrong date from a partial string.
  # Anything unparseable leaves the column alone rather than raising inside
  # the sign-in callback (a bad date shouldn't block login).
  def self.birthday_from(value)
    Date.iso8601(value.to_s)
  rescue Date::Error, TypeError
    nil
  end
  private_class_method :birthday_from

  # Providers send the `address` claim as either a hash or JSON-in-a-string;
  # both are handled. `street_address` holds the whole street, newline-joined
  # when there are two address lines.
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

  # Escape hatch for the first admin, who can't be promoted through the admin
  # panel (reaching it requires already being one). Two env lists since the
  # `email` claim may never arrive (see HACK_CLUB_OIDC_SCOPES);
  # BOOTSTRAP_ADMIN_HCA_IDS matches `sub`, which `openid` always sends.
  # Matched only against provider claims, never the unverified sign-in email box.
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

  # fulfiller role exists so the person posting prizes can see addresses
  # without the whole admin panel.
  def can_fulfil? = role_fulfiller? || admin?

  # Deliberately not grantable to a plain admin — limits the blast radius of
  # one compromised admin account.
  def can_assign_roles? = super_admin?

  # A super_admin may review their own submission — someone has to be able
  # to close out work nobody else can reach on a small programme. Still
  # visible as a self-approval in the record either way.
  def can_review_own_work? = super_admin?

  # Aged out mid-round: can still ship existing work and spend earned coins,
  # just can't start new projects. Set by an admin externally, not here.
  def can_start_projects? = !aged_out?

  # Verified as an eligible teenager by Hack Club Auth's identity check.
  # `ysws_eligible` is the provider's own "verified and a teen" claim.
  def identity_verified? = ysws_eligible?

  # A one-letter legal last name is almost always an initial typed into the
  # provider's profile. Prizes ship to this name, so it blocks submitting
  # until they fix it there; `last_name` is refreshed at every sign-in.
  def last_name_incomplete? = last_name.to_s.strip.length == 1

  # `ship_override` is Voyage's flag, like `aged_out`: an admin clearing
  # someone to ship while unverified. Sign-in never touches it, and it does
  # not cover a one-letter last name.
  def can_ship? = (identity_verified? || ship_override?) && !last_name_incomplete?

  # --- Suspension --------------------------------------------------------

  def suspended? = suspended_at.present?

  def suspend! = update_column(:suspended_at, Time.current)

  def unsuspend! = update_column(:suspended_at, nil)

  def role_label = role.humanize

  # Character name first — often the only name we have without the `profile`
  # scope. See HACK_CLUB_OIDC_SCOPES.
  def display_name = username.present? ? "@#{username}" : (name.presence || email.presence || hca_id)

  # Falls back to splitting `name` when first/last aren't sent separately.
  def postal_first_name = first_name.presence || name.to_s.split.first

  def postal_last_name = last_name.presence || name.to_s.split[1..]&.join(" ").presence

  # --- Onboarding --------------------------------------------------------

  def onboarded? = onboarding_done?

  # A row carrying a removed step value (e.g. the old point-buy step) falls
  # back to the first step, rather than breaking advance_onboarding!'s index math.
  def walkable_onboarding_step
    Onboarding::STEPS.include?(onboarding_step) ? onboarding_step : Onboarding::FIRST_STEP
  end

  # Proxied, not a redirect to a signed URL, since it's rendered into a
  # public page and the share card, and signed URLs expire. `only_path:` since
  # this is also called from jobs, not just requests.
  def portrait_url
    if avatar.attached?
      return Rails.application.routes.url_helpers.rails_storage_proxy_path(avatar, only_path: true)
    end


    Onboarding.portrait_url(portrait.presence || Onboarding::PORTRAITS.first)
  end


  # `done` isn't in Onboarding::STEPS, so this no-ops at the end instead of
  # indexing past it.
  def advance_onboarding!
    return if onboarded?

    index = Onboarding::STEPS.index(walkable_onboarding_step)
    update_column(:onboarding_step, self.class.onboarding_steps[Onboarding::STEPS[index + 1] || "done"])

    return unless onboarded?

    # No ledger entry here — ToursController writes it, once the walkthrough
    # is actually seen. Backgrounded since picking a username needs Slack.
    AssignUsernameJob.perform_later(user_id: id)
    Notices.welcome(self)
  end

  # --- Standing ----------------------------------------------------------
  #
  # Derived from the ledger on read, not cached in a column, to avoid a
  # second source of truth drifting from the audit trail.
  #
  # `coins`: total ever earned (XP), only goes up, drives rank.
  # `spendable_coins`: coins minus what's held by open (unrefunded) orders.

  def coins = LedgerEntry.coins_for(self)

  def spent_coins = shop_orders.where.not(status: :refunded).sum(:total_coins)

  def spendable_coins = coins - spent_coins

  # Gems are separate from coins: not XP, don't drive rank, granted only by
  # a reviewer marking work "high quality".
  def gems = LedgerEntry.gems_for(self)

  def spent_gems = shop_orders.where.not(status: :refunded).sum(:total_gems)

  def spendable_gems = gems - spent_gems

  def rank = Keep.rank_for(coins)

  # Returns [threshold, name], or nil at the top of the track.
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

  # Filtered against Notice::KEYS so a stale form value can't linger uselessly.
  def muted_notices = super.to_a.map(&:to_s) & Notice::KEYS

  # Takes the categories still ON (what a checkbox form submits) and stores
  # the inverse, so a category added later defaults to on for everybody.
  def keep_notices!(wanted)
    wanted = Array(wanted).map(&:to_s)
    update!(muted_notices: Notice::KEYS - wanted)
  end

  # --- The public profile ------------------------------------------------

  # Failing any check here is a 404, not a refusal, so this can't be used to
  # enumerate accounts.
  def profile_visible? = username.present? && profile_public?

  # Old usernames are never freed — a reused name would let old shared links
  # start pointing at a stranger.
  def rename!(to)
    previous = username

    transaction do
      self.username = to
      return false unless save

      FormerUsername.create!(user: self, username: previous) if previous.present? && previous != username
    end

    true
  end

  # `share_card_digest` hashes everything the drawing reads, so a repeat
  # unfurler request costs just a string compare.
  #
  # Rendering happens OUTSIDE the row lock: the image subprocess must not
  # hold up every other write to this user (and the connection pool). Two
  # simultaneous requests may both render; only the second attach lands
  # under the lock, and the digest check makes any later request free.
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

  # Skips self-edits (noise in an audit log) and lives in the model, not the
  # controller, so console edits get logged too.
  def record_admin_edit
    actor = Current.actor
    return if actor.blank? || actor == self

    changes = AdminAction.diff(self, AdminAction::USER_FIELDS)
    return if changes.empty?

    AdminAction.record(actor: actor, target: self, action: "user.updated", changes: changes)
  end

  def username_is_not_spoken_for
    return if username.blank? || !username_changed?

    if Usernames.reserved?(username)
      errors.add(:username, "is reserved")
    elsif FormerUsername.where(username: username).where.not(user_id: id).exists?
      errors.add(:username, "has already been used by somebody else")
    end
  end
end
