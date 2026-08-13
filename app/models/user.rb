# frozen_string_literal: true

# A participant. Created on first sign-in through Hack Club Auth and keyed on
# the OIDC `sub` claim, which is the only identifier the provider promises is
# stable. Email and name can both change under us.
class User < ApplicationRecord
  has_many :projects, dependent: :destroy
  has_many :hackatime_links, through: :projects

  encrypts :hackatime_access_token
  encrypts :hackatime_refresh_token

  validates :hca_id, presence: true, uniqueness: true

  # What someone is allowed to do, as one value rather than a drawer of
  # booleans. Ordered by how much they can do, so the predicates below can be
  # written as "at least a…" comparisons and a new rung is one line here.
  #
  #   participant  submits their own work and reads their own paper trail
  #   reviewer      opens the review panel, comments, approves, rejects
  #   admin         all of that, plus every user and every submission
  #   super_admin   all of that, plus handing out these roles
  # Prefixed, so the generated predicates are `role_admin?` and friends and the
  # capability questions below are free to keep the short names. `admin?` has
  # meant "may open the admin area" everywhere in this app since before there
  # were roles, and it has to keep meaning that: an exact-match `admin?` from
  # the enum would quietly start excluding super admins from every gate.
  enum :role, { participant: 0, reviewer: 1, admin: 2, super_admin: 3 },
       prefix: :role, validate: true, default: :participant

  scope :admins, -> { where(role: [ :admin, :super_admin ]) }
  scope :reviewers, -> { where(role: [ :reviewer, :admin, :super_admin ]) }

  # How far into the way in they got. New accounts start at the first step;
  # everyone who predates the character sheet was backfilled to `done` by the
  # migration, because handing a working account a character sheet on its next
  # page load is not onboarding, it is an interruption.
  #
  # Prefixed for the same reason `role` is, and here it is load-bearing rather
  # than tidy: an unprefixed value called `character` would define `User#done?`
  # and `User.character`, and one called `abilities` would collide with
  # `ActiveRecord::Base#attributes` if it were ever renamed to match the UI copy.
  enum :onboarding_step, { character: 0, abilities: 1, first_project: 2, done: 3 },
       prefix: :onboarding, validate: true, default: :character

  # Validated per step rather than always: a half-built character is the normal
  # state of a row between the first page and the last, and the model has to be
  # able to hold one. Each step's form runs its own context, so the step you are
  # on is the only thing being checked.
  with_options on: :character_step do
    validates :character_name, presence: true, length: { maximum: 40 }
    validates :kin, inclusion: { in: Onboarding::KIN_NAMES }
    validates :calling, inclusion: { in: Onboarding::CALLING_NAMES }
    validates :portrait, inclusion: { in: Onboarding::PORTRAITS }
  end

  validate :abilities_spend_the_whole_pool, on: :abilities_step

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

  # Escape hatch for the chicken-and-egg problem: the first admin cannot be
  # promoted through the admin panel, because reaching the admin panel
  # requires already being an admin.
  #
  # Two lists, because email is not guaranteed to arrive. This app cannot be
  # granted the `email` scope (see HACK_CLUB_OIDC_SCOPES), so if the provider
  # does not volunteer the claim, `BOOTSTRAP_ADMIN_EMAILS` has nothing to match
  # and there is no way to mint the first super admin at all.
  # `BOOTSTRAP_ADMIN_HCA_IDS` is the fallback that cannot fail: `sub` is the one
  # claim `openid` always carries. Sign in once, read your `hca_id` off the row
  # that just appeared, put it in `.env`, and sign in again.
  #
  # Both lists are matched against claims from the provider and nothing else. In
  # particular the front gate's email box is *not* consulted: it is unverified
  # text a visitor types, it reaches the provider as `login_hint` and never
  # touches this record, and matching a bootstrap list against it would let
  # anyone who can guess an admin's address type their way to super admin.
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
  # Every gate in the app asks one of these three questions rather than testing
  # a role directly, so adding a rung to the ladder never means hunting for
  # `role == :admin` in a view.

  def admin? = role_admin? || role_super_admin?

  def super_admin? = role_super_admin?

  def can_review? = role_reviewer? || admin?

  # Handing out roles is the one power an admin does not have. Otherwise
  # "administrator" and "can appoint administrators" are the same job, and the
  # blast radius of one compromised admin account is the whole program.
  def can_assign_roles? = super_admin?

  def role_label = role.humanize

  # The character's name comes first: it is the one a participant chose, and on
  # a community app that cannot be granted the `profile` scope it is very often
  # the only name we have at all. See HACK_CLUB_OIDC_SCOPES.
  def display_name = character_name.presence || name.presence || email.presence || hca_id

  # --- Onboarding --------------------------------------------------------

  def onboarded? = onboarding_done?

  def character? = character_name.present?

  def portrait_url = Onboarding.portrait_url(portrait.presence || Onboarding::PORTRAITS.first)

  # `[[label, score]]` in the order the sheet lists them, for the views.
  def ability_scores
    Onboarding::ABILITIES.map { |key, label, _hint| [ label, public_send(key) ] }
  end

  # Moves to the next step, or finishes. Idempotent at the end: `done` is not
  # one of `Onboarding::STEPS` — it is the state of having no step — so calling
  # this on someone already finished has to be a no-op rather than an attempt
  # to index past the end of the list.
  def advance_onboarding!
    return if onboarded?

    index = Onboarding::STEPS.index(onboarding_step)
    update_column(:onboarding_step, self.class.onboarding_steps[Onboarding::STEPS[index + 1] || "done"])
  end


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

  def disconnect_hackatime!
    update!(
      hackatime_access_token: nil,
      hackatime_refresh_token: nil,
      hackatime_token_expires_at: nil
    )
  end

  private

  # One pool, spent to the last point. The counter beside the form does this
  # arithmetic live, but the form is not where it is decided: the browser can be
  # told anything, and a character sheet nobody else can beat is only true while
  # it is checked here.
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
                        "points — #{over.positive? ? "#{over} too many" : "#{-over} still to spend"}.")
    end
  end
end
