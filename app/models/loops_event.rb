# frozen_string_literal: true

# The latest event of each kind for a member, synced to Airtable so a Loops workflow can email about it.
# Recorded whatever the member's Slack settings are, since the email doesn't depend on them.
class LoopsEvent < ApplicationRecord
  belongs_to :user

  # Loops property names for each email's ID, name and optional detail. Each email reads only its own
  # properties, so two different events in one sync can't mix their values.
  FIELDS = {
    "order_placed" => %w[voyagePlacedOrderId voyagePlacedItem],
    "project_approved" => %w[voyageApprovedProjectId voyageApprovedProjectTitle],
    "project_rejected" => %w[voyageRejectedProjectId voyageRejectedProjectTitle],
    "order_shipped" => %w[voyageShippedOrderId voyageShippedItem],
    "order_problem" => %w[voyageProblemOrderId voyageProblemItem],
    "coins_removed" => %w[voyageCoinsRemovedProjectId voyageCoinsRemovedProjectTitle voyageCoinsRemovedReason],
    "circuit_invited" => %w[voyageInvitedCircuitId voyageInvitedCircuitName voyageCircuitInviter]
  }.freeze
  KEYS = FIELDS.keys.freeze

  REASONS = {
    integrity_failed: "%{title} failed an integrity check and needs another review.",
    orders_held: "Your open shop orders are on hold until then.",
    approval_reversed: "Staff reversed the approval of %{title}.",
    approval_reversed_with_note: "Staff reversed the approval of %{title}: %{note}"
  }.freeze

  # Loops caps a property value at 500 characters.
  MAX_VALUE = 450

  def self.timestamp_property(key) = "voyage#{key.camelize}"

  def self.properties = FIELDS.values.flatten

  def self.record!(user, key, id:, name:, detail: nil)
    key = key.to_s
    id_field, name_field, detail_field = FIELDS.fetch(key) { raise ArgumentError, "unknown Loops event #{key}" }
    raise ArgumentError, "#{key} takes no detail" if detail && detail_field.nil?

    data = { id_field => id.to_s, name_field => name.to_s.truncate(MAX_VALUE) }
    data[detail_field] = detail.to_s.truncate(MAX_VALUE) if detail_field
    save_latest(user, key, data)
    AirtableSyncJob.perform_later(user_ids: [ user.id ])
  end

  # Not upsert: that needs the unique index on user_id and key, and this code keeps running while a migration
  # removes it. Only the id is read, because a prepared SELECT * fails once that migration adds a column.
  def self.save_latest(user, key, data)
    events = where(user_id: user.id, key: key)
    now = Time.current
    attributes = { data: data, occurred_at: now, updated_at: now }
    return if update_latest(events, attributes)

    transaction(requires_new: true) { insert!({ user_id: user.id, key: key, **attributes }) }
  rescue ActiveRecord::RecordNotUnique
    update_latest(events, attributes)
  end
  private_class_method :save_latest

  def self.update_latest(events, attributes)
    id = events.order(occurred_at: :desc).pick(:id)
    id.present? && where(id: id).update_all(attributes).positive?
  end
  private_class_method :update_latest

  def self.coins_removed_reason(project, note: nil, orders_held: false, reversed: false)
    title = project.title
    return format(REASONS[note.present? ? :approval_reversed_with_note : :approval_reversed], title:, note:) if reversed

    [ format(REASONS[:integrity_failed], title:), (REASONS[:orders_held] if orders_held) ].compact.join(" ")
  end
end
