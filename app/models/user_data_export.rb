# frozen_string_literal: true

# Everything a member entered or earned, as one JSON document they can download.
# Staff-only fields (review notes, fraud scores, admin notes) and credentials are left out.
class UserDataExport
  USER_FIELDS = %w[username name first_name last_name email phone birthday country state city postal_code
                   address_first_name address_last_name address_line_1 address_line_2 bio tagline
                   time_zone slack_id hackatime_username lapse_handle verification_status ysws_eligible
                   streak_days longest_streak_days profile_public created_at].freeze
  PROJECT_FIELDS = %w[id title description repo_url demo_url project_type platforms status
                      shipped_at released_at deleted_at created_at updated_at].freeze
  DEVLOG_FIELDS = %w[id project_id body link status covered_seconds created_at edited_at].freeze
  LEDGER_FIELDS = %w[id kind reason coins gems source_type source_id created_at].freeze
  ORDER_FIELDS = %w[id item_name quantity option_values status unit_coins total_coins unit_gems total_gems
                    region shipping_name shipping_address user_note external_note
                    approved_at fulfilled_at rejected_at refunded_at created_at].freeze
  COMMENT_FIELDS = %w[id body created_at].freeze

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
      likes: user.likes.order(:id).map { { type: it.likeable_type, id: it.likeable_id, at: it.created_at } }
    }
  end

  private

  attr_reader :user

  def rows(scope, fields) = scope.map { it.attributes.slice(*fields) }
end
