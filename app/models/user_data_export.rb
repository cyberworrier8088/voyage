# frozen_string_literal: true

# Everything a member entered or earned, as one JSON document they can download.
# Staff-only fields (review notes, fraud scores, admin notes) and credentials are left out.
class UserDataExport
  USER_FIELDS = %w[username name first_name last_name email phone birthday country state city postal_code
                   address_first_name address_last_name address_line_1 address_line_2 bio tagline
                   time_zone slack_id hackatime_username lapse_handle verification_status ysws_eligible
                   streak_days longest_streak_days avatar_parts created_at].freeze
  PROJECT_FIELDS = %w[id title description repo_url demo_url project_type platforms status
                      shipped_at released_at deleted_at created_at updated_at].freeze
  DEVLOG_FIELDS = %w[id project_id body link status covered_seconds created_at edited_at].freeze
  LEDGER_FIELDS = %w[id kind reason coins gems source_type source_id created_at].freeze
  ORDER_FIELDS = %w[id item_name quantity option_values status unit_coins total_coins unit_gems total_gems
                    region shipping_name shipping_address user_note external_note
                    approved_at fulfilled_at rejected_at refunded_at created_at].freeze
  COMMENT_FIELDS = %w[id body created_at].freeze
  BADGE_FIELDS = %w[key pinned_at created_at].freeze
  STICKER_FIELDS = %w[key created_at].freeze
  PLACED_STICKER_FIELDS = %w[user_id kind x y rotation created_at].freeze
  CATCH_FIELDS = %w[species weight_grams perfect created_at].freeze
  ENROLLMENT_FIELDS = %w[campaign_id campaign_path_id status started_at completed_at
                         reward_order_id reward_declined_at].freeze
  CIRCUIT_FIELDS = %w[circuit_id joined_at left_at].freeze
  NOTIFICATION_FIELDS = %w[kind title body path read_at created_at].freeze
  TBH_FIELDS = %w[bank lifetime manual_clicks prestige producers upgrades created_at updated_at].freeze

  def initialize(user)
    @user = user
  end

  def filename = "#{Keep::NAME.parameterize}-data-#{user.username.presence || user.id}-#{Date.current.iso8601}.json"

  def to_json(*) = JSON.pretty_generate(as_json)

  def as_json(*)
    {
      exported_at: Time.current.iso8601,
      account: user.attributes.slice(*USER_FIELDS),
      projects: rows(Project.including_deleted.where(user: user).order(:id), PROJECT_FIELDS),
      devlogs: rows(user.devlogs.order(:id), DEVLOG_FIELDS),
      coin_history: rows(user.ledger_entries.order(:id), LEDGER_FIELDS),
      shop_orders: rows(user.shop_orders.order(:id), ORDER_FIELDS),
      devlog_comments: rows(user.authored_devlog_comments.order(:id), COMMENT_FIELDS + %w[devlog_id]),
      profile_notes_written: rows(user.authored_profile_comments.order(:id), COMMENT_FIELDS + %w[user_id]),
      follows: user.follows.order(:id).map { { type: it.followable_type, id: it.followable_id, at: it.created_at } },
      likes: user.likes.order(:id).map { { type: it.likeable_type, id: it.likeable_id, at: it.created_at } },
      badges: rows(user.badges.order(:id), BADGE_FIELDS),
      stickers: rows(user.sticker_grants.order(:id), STICKER_FIELDS),
      guestbook_stickers_placed: rows(user.placed_guestbook_stickers.order(:id), PLACED_STICKER_FIELDS),
      fish_catches: rows(user.fish_catches.order(:id), CATCH_FIELDS),
      campaign_enrollments: rows(user.campaign_enrollments.order(:id), ENROLLMENT_FIELDS),
      circuit_memberships: rows(user.circuit_memberships.order(:id), CIRCUIT_FIELDS),
      notifications: rows(user.notifications.order(:id), NOTIFICATION_FIELDS),
      tbh_game: user.tbh_game&.attributes&.slice(*TBH_FIELDS)
    }
  end

  private

  attr_reader :user

  def rows(scope, fields) = scope.map { it.attributes.slice(*fields) }
end
