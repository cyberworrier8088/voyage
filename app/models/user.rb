# frozen_string_literal: true

# A participant. Created on first sign-in through Hack Club Auth and keyed on
# the OIDC `sub` claim, which is the only identifier the provider promises is
# stable — email and name can both change under us.
class User < ApplicationRecord
  has_many :projects, dependent: :destroy
  has_many :hackatime_links, through: :projects

  encrypts :hackatime_access_token
  encrypts :hackatime_refresh_token

  validates :hca_id, presence: true, uniqueness: true

  scope :admins, -> { where(admin: true) }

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
    # community app may not have them — leave the old value rather than
    # clobbering it with nil.
    user.slack_id = raw["slack_id"] if raw.key?("slack_id")
    user.verification_status = raw["verification_status"] if raw.key?("verification_status")
    user.ysws_eligible = ActiveModel::Type::Boolean.new.cast(raw["ysws_eligible"]) || false if raw.key?("ysws_eligible")

    user.admin = true if user.new_record? && bootstrap_admin?(user.email)

    user.save!
    user
  end

  # Escape hatch for the chicken-and-egg problem: the first admin cannot be
  # promoted through the admin panel, because reaching the admin panel
  # requires already being an admin.
  def self.bootstrap_admin?(email)
    return false if email.blank?

    ENV.fetch("BOOTSTRAP_ADMIN_EMAILS", "")
       .split(",").map { |e| e.strip.downcase }.reject(&:blank?)
       .include?(email.strip.downcase)
  end

  def display_name = name.presence || email.presence || hca_id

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
end
