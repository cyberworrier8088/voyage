# frozen_string_literal: true

# A participant. Created on first sign-in through Hack Club Auth and keyed on
# the OIDC `sub` claim, which is the only identifier the provider promises is
# stable. Email and name can both change under us.
class User < ApplicationRecord
  # `restrict_with_error` and not `destroy`: nothing in this app is ever
  # permanently deleted, and a cascade is the one path that would delete a
  # submission (and every award and trail entry hanging off it) without
  # anybody having decided to. Nothing in the UI destroys a user today; this is
  # what keeps that true if something ever tries.
  has_many :projects, dependent: :restrict_with_error
  has_many :hackatime_links, through: :projects
  # Same reasoning as projects: a ledger that a cascade could erase is not a
  # ledger.
  has_many :awards, dependent: :restrict_with_error
  # Two sides of the audit trail: what was done *to* this account, and what
  # this account did to others. Both restricted for the same reason as the
  # ledger: a trail a cascade can erase is not a trail.
  has_many :devlogs, dependent: :restrict_with_error
  has_many :badges, dependent: :restrict_with_error
  # The only association here that is genuinely disposable: a day row is a
  # cache of what Hackatime already knows, rebuildable from the API and the
  # ledger, and it holds nothing nobody could recover.
  has_many :activity_days, -> { order(:on) }, dependent: :destroy, inverse_of: :user
  has_many :admin_actions, as: :target, dependent: :restrict_with_error
  has_many :authored_admin_actions, class_name: "AdminAction", foreign_key: :actor_id,
           dependent: :restrict_with_error, inverse_of: :actor

  has_many :former_usernames, dependent: :restrict_with_error

  # The 1200x630 PNG a chat client draws when somebody pastes a link to the
  # public page. Derived art and nothing else, so replacing it purges the old
  # blob: this is the one thing hanging off a user that is genuinely disposable
  # and rebuildable from the row, which is why it is the one thing here that
  # does not say `restrict_with_error`.
  has_one_attached :share_card

  # The Slack profile picture, downloaded once by FetchAvatarJob. Held rather
  # than hotlinked because the share card is drawn against a file on disk, and
  # so a Slack outage does not blank every face in the app.
  has_one_attached :avatar

  encrypts :hackatime_access_token
  encrypts :hackatime_refresh_token

  validates :hca_id, presence: true, uniqueness: true

  # The address of the public profile. Folded to lowercase on the way in, so
  # the unique index below is the whole of the uniqueness rule and /u/Aldren
  # and /u/aldren are one page.
  normalizes :username, with: ->(name) { Usernames.normalize(name) }

  # Nil until one is chosen, which is the state every account is in between
  # the first sign-in and the end of onboarding.
  validates :username, format: { with: Usernames::FORMAT,
                                 message: "can only use letters, digits, hyphens and underscores, " \
                                          "and has to start with a letter or a digit" },
                       length: { in: Usernames::MIN_LENGTH..Usernames::MAX_LENGTH },
                       uniqueness: true, allow_nil: true
  validate :username_is_not_spoken_for

  # What someone is allowed to do, as one value rather than a drawer of
  # booleans. Ordered by how much they can do, so the predicates below can be
  # written as "at least a…" comparisons and a new rung is one line here.
  #
  #   participant  submits their own work and reads their own paper trail
  #   reviewer      opens the review panel, comments, approves, rejects
  #   admin         all of that, plus every user and every submission
  #   super_admin   all of that, plus handing out these roles
  # Prefixed so the capability questions below keep the short names: an
  # exact-match `admin?` from the enum would quietly start excluding super
  # admins from every gate that has always meant "may open the admin area".
  enum :role, { participant: 0, reviewer: 1, admin: 2, super_admin: 3 },
       prefix: :role, validate: true, default: :participant

  scope :admins, -> { where(role: [ :admin, :super_admin ]) }
  scope :reviewers, -> { where(role: [ :reviewer, :admin, :super_admin ]) }

  # How far into the way in they got. Accounts predating the character sheet
  # were backfilled to `done` by the migration.
  #
  # Prefixed, and load-bearing here: unprefixed, `character` would define
  # `User#done?` and `User.character`.
  enum :onboarding_step, { character: 0, abilities: 1, first_project: 2, done: 3 },
       prefix: :onboarding, validate: true, default: :character

  # Validated per step: a half-built character is the normal state of a row
  # between the first page and the last, and the model has to hold one.
  with_options on: :character_step do
    validates :character_name, presence: true, length: { maximum: 40 }
    validates :character_class, inclusion: { in: Onboarding::CLASS_NAMES }
    validates :portrait, inclusion: { in: Onboarding::PORTRAITS }
  end

  # Not `on:` anything, unlike the character sheet: a guild is never typed by
  # anybody, so the only way a wrong one gets here is a bug, and a bug should
  # not be able to write one on any path.
  validates :guild, inclusion: { in: Onboarding::GUILD_NAMES }, allow_nil: true

  validate :abilities_spend_the_whole_pool, on: :abilities_step

  # Dealt at creation rather than when the way in finishes, so there is never
  # a row without one and nothing downstream has to hold a blank. It confers
  # nothing and is never re-rolled: a guild you can leave by refreshing is not
  # a guild.
  before_create { self.guild ||= Onboarding.random_guild }

  # The face is the Slack profile picture now, so this is only the stand-in for
  # somebody the bot cannot reach. Dealt rather than asked for: one fewer
  # question on the way in, and six silhouettes shared out beats one silhouette
  # repeated.
  before_create { self.portrait ||= Onboarding::PORTRAITS.sample }

  after_update :record_admin_edit

  # Everything Hack Club Auth tells us that we care about, in one place, so
  # the callback and the tests agree on the mapping.
  #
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

    # The bootstrap list mints super admins, not admins: the first account
    # through the door has to be able to appoint the second.
    user.role = :super_admin if user.new_record? && bootstrap_admin?(user)

    user.save!
    user
  end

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
  #
  # Every gate asks one of these rather than testing a role directly.

  def admin? = role_admin? || role_super_admin?

  def super_admin? = role_super_admin?

  def can_review? = role_reviewer? || admin?

  # The one power an admin does not have: otherwise the blast radius of one
  # compromised admin account is the whole program.
  def can_assign_roles? = super_admin?

  def role_label = role.humanize

  # The character's name first: without the `profile` scope it is very often
  # the only name we have. See HACK_CLUB_OIDC_SCOPES.
  def display_name = character_name.presence || name.presence || email.presence || hca_id

  # --- Onboarding --------------------------------------------------------

  def onboarded? = onboarding_done?

  def character? = character_name.present?

  # The Slack picture if we have managed to fetch one, and a silhouette if not.
  # `portrait` is dealt at creation rather than chosen, so the fallback is at
  # least not the same face for everybody who has no Slack account.
  def portrait_url
    # Proxied rather than redirected: this address is rendered into a page that
    # anybody can load and into the share card's markup, and a redirect to a
    # signed URL expires. `only_path`, because this is reached from jobs and
    # from the card as well as from a request, and outside a request there is
    # no host to infer.
    if avatar.attached?
      return Rails.application.routes.url_helpers.rails_storage_proxy_path(avatar, only_path: true)
    end


    Onboarding.portrait_url(portrait.presence || Onboarding::PORTRAITS.first)
  end


  # Idempotent at the end: `done` is not one of `Onboarding::STEPS`, so this
  # has to no-op rather than index past the end of the list.
  def advance_onboarding!
    return if onboarded?

    index = Onboarding::STEPS.index(onboarding_step)
    update_column(:onboarding_step, self.class.onboarding_steps[Onboarding::STEPS[index + 1] || "done"])

    return unless onboarded?

    # The first advance lands in the first session, before anything has been
    # built or judged: finishing the way in is itself the first act, so the
    # sheet a newcomer lands on has a number on it that they put there.
    Award.grant!(user: self, kind: :enlisted)
    # The address of the public page, decided off the request cycle because
    # deciding it well means asking Slack. Nothing is public until it lands.
    AssignUsernameJob.perform_later(user_id: id)
    # Sent here rather than at account creation. At sign-up there is no
    # character and no sheet, so a DM then points at the form somebody is
    # already filling in.
    Notices.welcome(self)
  end

  # --- Standing ----------------------------------------------------------
  #
  # Every one of these is derived from the ledger on the spot rather than kept
  # in a column. Two sources of truth for a number somebody cares about is how
  # a display drifts from an audit trail, and these are cheap: an integer sum
  # over one indexed column.

  def coins = Award.coins_for(self)

  def rank = Keep.rank_for(coins)

  # `[threshold, name]`, or nil at the top of the track. Nil is a real state to
  # draw and not an edge case: "nothing further to earn" is a different thing
  # to say than "0 to go".
  def next_rank = Keep.next_rank_for(coins)

  # What the four abilities are *now*: what was chosen at the character sheet,
  # plus everything earned since. The point-buy numbers are the starting
  # position, not the whole story, and until the ledger existed they were the
  # whole story and never moved again.
  def ability_scores
    earned = Award.ability_points_for(self)

    Onboarding::ABILITY_KEYS.index_with do |key|
      public_send(key).to_i + earned[key.to_s].to_i
    end
  end

  # --- Days and streaks --------------------------------------------------

  # Their zone, not the server's. Nullable until something tells us. The
  # browser can, and Slack's `users.info` carries a `tz`, and UTC is a guess
  # in the meantime, so nothing should announce a boundary as though it were
  # certain.
  def time_zone_or_default = time_zone.presence || "UTC"

  # What day it is where they are. A UTC day boundary breaks a streak at 3am
  # for half the world.
  def today = Time.current.in_time_zone(time_zone_or_default).to_date

  # Tracked seconds across every submission they have. `where(project:
  # projects)` and not a join, so Project's default scope is applied once and
  # visibly: time on a submission that was taken down does not count.
  def counted_seconds = HackatimeLink.where(project: projects).sum(:counted_seconds)

  def counted_hours = (counted_seconds / 3600.0).round(1)

  def streak? = streak_days.positive?

  # --- Hackatime ---------------------------------------------------------

  # A token we hold but that has expired is not a connection. Treat it as
  # disconnected so the UI prompts a reconnect instead of 401-ing later.
  def hackatime_connected?
    hackatime_access_token.present? && !hackatime_token_expired?
  end

  def hackatime_token_expired?
    hackatime_token_expires_at.present? && hackatime_token_expires_at <= Time.current
  end

  # The date this user's Hackatime time starts counting from. Their own
  # override wins; otherwise the program-wide default. Nil means no window is
  # set at all and all time counts.
  def counting_start_on
    hackatime_start_on || Setting.current.default_hackatime_start_on
  end

  # True when the start date comes from the program default rather than a
  # per-user override. The admin panel shows this so it is obvious which
  # users have been individually adjusted.
  def inherits_start_date? = hackatime_start_on.nil?

  # --- Notifications -----------------------------------------------------

  # The categories this account has switched off, as strings. Normalised on the
  # way in so an unknown key from a stale form cannot sit in the column
  # silencing nothing and confusing the panel.
  def muted_notices = super.to_a.map(&:to_s) & Notice::KEYS

  def muted?(category) = muted_notices.include?(category.to_s)

  # Takes the categories that are still *on*, because that is what a form of
  # checkboxes submits. The column stores the inverse, so a category added to
  # the catalogue later starts switched on for everybody rather than silently
  # muted for every existing account.
  def keep_notices!(wanted)
    wanted = Array(wanted).map(&:to_s)
    update!(muted_notices: Notice::KEYS - wanted)
  end

  # --- The public profile ------------------------------------------------

  # Whether /u/:username answers for this account. Three things have to be
  # true, and the page is a 404 rather than a refusal if any of them is not:
  # there has to be a name to answer on, a character to show, and the
  # participant has to have left the switch on.
  def profile_visible? = username.present? && character? && profile_public?

  # Changing the name a link points at. The old one is kept forever rather
  # than freed: somebody has already shared it, and a name that can be picked
  # up by the next person is a link that quietly starts pointing at a stranger.
  #
  # Returns false with errors set, like `update`, so a form can render them.
  def rename!(to)
    previous = username

    transaction do
      self.username = to
      return false unless save

      FormerUsername.create!(user: self, username: previous) if previous.present? && previous != username
    end

    true
  end

  # The name to fill a first-time form in with. Asks Slack, so it is a network
  # call and belongs nowhere near a render of somebody else's page.
  def suggested_username = Usernames.suggest_for(self)

  # The stored PNG, redrawn only when something on it has changed.
  #
  # `share_card_digest` is everything the drawing reads, hashed, so an unfurler
  # hitting this a hundred times in a minute costs a hundred string compares
  # and one file read. The lock is for the cold case: a link posted to a busy
  # channel arrives as a burst of simultaneous requests, and without it every
  # one of them would shell out to ImageMagick to produce the same bytes.
  def share_card!
    wanted = ShareCard.digest_for(self)
    return share_card if share_card.attached? && share_card_digest == wanted

    with_lock do
      reload
      return share_card if share_card.attached? && share_card_digest == wanted

      png = ShareCard.new(self).to_png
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

  # An admin editing somebody else's account. Not a self-edit: the same form is
  # how an admin fixes their own row, and "you changed your own start date" is
  # noise in a log that exists to answer "who did this to me".
  #
  # In the model and not the controller, so a console session or a future
  # endpoint is trailed too, the same reasoning as Project#record_edit, and the
  # same `from`/`to` shape so one reader renders both.
  def record_admin_edit
    actor = Current.actor
    return if actor.blank? || actor == self

    changes = AdminAction.diff(self, AdminAction::USER_FIELDS)
    return if changes.empty?

    AdminAction.record(actor: actor, target: self, action: "user.updated", changes: changes)
  end

  # Reserved names, and names another account has already answered to. Both
  # are "taken" as far as somebody choosing one is concerned, and the reason is
  # said out loud rather than folded into one vague message: "that one is
  # spoken for" and "that one looks like staff" are different problems with
  # different fixes.
  def username_is_not_spoken_for
    return if username.blank? || !username_changed?

    if Usernames.reserved?(username)
      errors.add(:username, "is reserved")
    elsif FormerUsername.where(username: username).where.not(user_id: id).exists?
      errors.add(:username, "has already been used by somebody else")
    end
  end

  # One pool, spent to the last point. The counter beside the form does this
  # live, but the browser can be told anything.
  def abilities_spend_the_whole_pool
    given = Onboarding::ABILITY_KEYS.index_with { |key| public_send(key) }

    if given.value?(nil)
      errors.add(:base, "Give every ability a number.")
    elsif given.values.any? { |n| !n.between?(Onboarding::ABILITY_MIN, Onboarding::ABILITY_MAX) }
      errors.add(:base, "Every ability has to be between #{Onboarding::ABILITY_MIN} " \
                        "and #{Onboarding::ABILITY_MAX}.")
    elsif given.values.sum != Onboarding::ABILITY_POOL
      over = given.values.sum - Onboarding::ABILITY_POOL
      errors.add(:base, "You have spent #{given.values.sum} of your #{Onboarding::ABILITY_POOL} " \
                        "points, #{over.positive? ? "#{over} too many" : "#{-over} still to spend"}.")
    end
  end
end
