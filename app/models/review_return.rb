# frozen_string_literal: true

# At most one open return per round (partial unique index); resolving patches the Airtable row with the corrected fields.
class ReviewReturn < ApplicationRecord
  belongs_to :hour_review
  belongs_to :requested_by, class_name: "User"

  has_one :project, through: :hour_review

  validates :reason, presence: true, length: { maximum: 2_000 }
  CORRECTION_PREFIX = "Corrected after a return:"
  MAX_LENGTH = 5_000

  # Each field the reviewer wrote at approval, with its form label. approval_justification is a project event, not a column.
  LABELS = { technical_features: "Technical features", approval_justification: "Hour justification",
             adjustment_reason: "Adjustment reason", alternate_tracking: "Alternate tracking" }.freeze
  COLUMNS = { technical_features: :technical_features, adjustment_reason: :justification,
              alternate_tracking: :alternate_tracking }.freeze

  validates :corrected_justification, length: { maximum: MAX_LENGTH }, allow_blank: true

  scope :open, -> { where(resolved_at: nil) }
  scope :newest_first, -> { order(created_at: :desc) }

  def resolved? = resolved_at.present?

  def reviewer = hour_review.reviewer

  # The adjustment reason is only there to edit when the reviewer moved the hours.
  def written
    @written ||= begin
      fields = { technical_features: hour_review.technical_features, approval_justification: row.hour_justification }
      fields[:adjustment_reason] = hour_review.justification if row.reviewer_adjusted?
      fields[:alternate_tracking] = hour_review.alternate_tracking
      fields.transform_values { normalized(it) }
    end
  end

  def corrections_from(params)
    written.keys.index_with { normalized(params[it]) }
  end

  # A round with no hour justification on record can be resolved without writing one.
  def required?(field)
    case field
    when :alternate_tracking then !row.hackatime_linked?
    when :approval_justification then written[field].present?
    else true
    end
  end

  # nil when the corrections can be saved.
  def correction_error(corrections)
    blank = corrections.keys.find { required?(it) && corrections[it].blank? }
    return "Alternate tracking can't be blank when no Hackatime project is linked." if blank == :alternate_tracking
    return "#{LABELS.fetch(blank)} can't be blank." if blank
    return "Each field must be 5,000 characters or fewer." if corrections.values.any? { it.length > MAX_LENGTH }

    "You haven't changed anything. Edit at least one field before saving." if changed_from_written(corrections).empty?
  end

  # Patches Airtable first: if the patch fails, the return stays open and the caller retries.
  # Returns the changed fields, or false when the return was already resolved.
  def resolve!(corrections, by:)
    return false if resolved?

    error = correction_error(corrections)
    raise ArgumentError, error if error

    changed = changed_from_written(corrections)
    review = hour_review
    review.assign_attributes(changed.slice(*COLUMNS.keys).transform_keys(COLUMNS).transform_values(&:presence))
    Airtable::YswsRecord.patch_corrections!(review, changed)

    transaction do
      update!(corrected_justification: review.technical_features, resolved_at: Time.current)
      # Skips HourReview validations: the round is already approved and exported.
      review.save!(validate: false)
      changed.each { |field, text| log_correction(field, text, by) }
    end
    changed
  rescue Airtable::Client::Error
    hour_review.restore_attributes
    raise
  end

  private

  def row = @row ||= Airtable::YswsRow.new(hour_review)

  # A textarea submits CRLF, and the stored text can hold either, so both sides are compared with LF.
  def normalized(text) = text.to_s.gsub("\r\n", "\n").strip

  def changed_from_written(corrections) = corrections.reject { |field, text| text == written[field] }

  def log_correction(field, text, by)
    label = "#{LABELS.fetch(field)}: " unless field == :technical_features
    hour_review.project.events.create!(
      actor: by, kind: :justified, visibility: :internal,
      body: [ "#{CORRECTION_PREFIX} #{label}#{text.presence || "removed"}",
              (HourReview::UNIFIED_NOTE if hour_review.unified_submitted?) ].compact.join("\n"),
      details: { "hour_review_id" => hour_review.id, "field" => field.to_s, "text" => text }
    )
  end
end
