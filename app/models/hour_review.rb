# frozen_string_literal: true

# `tracked_seconds` and `ai_seconds` are this round's window only, copied from the ship snapshot.
class HourReview < ApplicationRecord
  include Hours

  # The share of AI-coded time that counts is documented here and nowhere else, so a change is one number in one place.
  AI_SHARE = Rational(1, 3)
  # The most of the approved hours that art time (Aseprite, Blender, Figma, art-tagged Lapse) may make up.
  ART_SHARE = Rational(3, 10)

  belongs_to :project
  belongs_to :project_including_deleted, -> { including_deleted }, class_name: "Project",
                                                                  foreign_key: :project_id, optional: true
  belongs_to :reviewer, class_name: "User", optional: true
  belongs_to :ship_snapshot, optional: true
  belongs_to :corrected_by, class_name: "User", optional: true
  has_many :review_returns, dependent: :destroy

  validates :approved_seconds, :tracked_seconds, :ai_seconds, :computed_seconds, :art_seconds,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  # Only when the reviewer moved the number: an approval that takes the computed figure is its own explanation.
  validates :justification, presence: {
    message: "is needed when the hours are changed from the computed figure"
  }, if: -> { adjusted? && !corrected? }
  validates :correction_reason, presence: true, if: :corrected?

  # Nobody approves hours that were never tracked, enforced here so a console cannot get around it.
  validate :approved_within_the_window

  scope :newest_first, -> { order(created_at: :desc) }
  scope :live, -> { where(reverted_at: nil) }
  scope :reverted, -> { where.not(reverted_at: nil) }
  scope :exported, -> { where.not(airtable_record_id: nil) }
  scope :with_open_return, -> { where(id: ReviewReturn.open.select(:hour_review_id)) }
  scope :without_open_return, -> { where.not(id: ReviewReturn.open.select(:hour_review_id)) }

  # Mirrors #state, so each round is in exactly one of these.
  def self.in_state(state)
    case state.to_sym
    when :reverted then reverted
    when :not_exported then live.where(airtable_record_id: nil)
    when :returned then live.exported.with_open_return
    when :submitted then live.exported.without_open_return.where.not(unified_submitted_at: nil)
    when :awaiting_second_pass then live.exported.without_open_return.where(unified_submitted_at: nil)
    else raise ArgumentError, "unknown hour review state: #{state}"
    end
  end

  def window_art_seconds = art_seconds.to_i.clamp(0, tracked_seconds)

  def window_ai_seconds = [ ai_seconds, tracked_seconds - window_art_seconds ].min

  def typed_seconds = tracked_seconds - window_art_seconds - window_ai_seconds

  # Art and AI time are separate heartbeats, so art comes off first and AI is reduced within the rest.
  def self.compute(tracked_seconds:, ai_seconds:, ai_reduced: true, art_seconds: 0)
    art = art_seconds.to_i.clamp(0, tracked_seconds)
    rest = tracked_seconds - art
    ai = [ ai_seconds, rest ].min
    kept_ai = ai_reduced ? (ai * AI_SHARE).round : ai
    other = (rest - ai) + kept_ai
    other + [ art, art_allowance(other) ].min
  end

  # Art may be ART_SHARE of the total, so of the other hours it may be ART_SHARE / (1 - ART_SHARE).
  def self.art_allowance(other_seconds) = (other_seconds * ART_SHARE / (1 - ART_SHARE)).floor

  def recompute
    self.computed_seconds = self.class.compute(
      tracked_seconds: tracked_seconds, ai_seconds: ai_seconds, ai_reduced: ai_reduced, art_seconds: art_seconds
    )
  end

  def ai_deduction_seconds = ai_reduced ? window_ai_seconds - (window_ai_seconds * AI_SHARE).round : 0

  def art_deduction_seconds = tracked_seconds - ai_deduction_seconds - computed_seconds

  def kept_art_seconds = window_art_seconds - art_deduction_seconds

  def manual_adjustment_seconds = approved_seconds - computed_seconds

  def adjusted? = approved_seconds != computed_seconds

  def exported? = airtable_record_id.present?

  def reverted? = reverted_at.present?

  def unified_submitted? = unified_submitted_at.present?

  def corrected? = corrected_at.present?

  def state
    if reverted? then :reverted
    elsif !exported? then :not_exported
    elsif open_return then :returned
    elsif unified_submitted? then :submitted
    else :awaiting_second_pass
    end
  end

  UNIFIED_NOTE = "The round was already submitted, so the Unified DB record needs a manual update."

  # A round submitted to Unified is still correctable: the Unified record is out of reach, so staff are told to change it.
  def correctable? = !reverted? && current_round?

  # The latest standing round; an older round's grant can't be told apart from a newer one's.
  def current_round? = project.hour_reviews.live.newest_first.pick(:id) == id

  # A held project can't reship, so only the latest round can have an unpaid payout.
  def payout_held? = current_round? && project.awaiting_release?

  # At most one, held by the partial unique index.
  def open_return = review_returns.open.first

  # Airtable is patched last inside the transaction: a failed patch rolls the row back, and a failed save never reaches Airtable.
  # `reason` is for staff only. `member_reason` goes in the member's DM, notification and coin ledger.
  def correct_hours!(seconds:, by:, reason:, member_reason:)
    raise ArgumentError, "a correction needs both reasons" if reason.blank? || member_reason.blank?
    return false unless correctable?

    was = approved_seconds
    assign_attributes(approved_seconds: seconds, corrected_at: Time.current, corrected_by: by,
                      correction_reason: reason)
    # Raising the hours is checked against the current tags; lowering them, as a fraud deduction does, never is.
    if seconds > was && ship_snapshot&.art_figures_fetched?
      self.art_seconds = ship_snapshot.window_art_seconds
      recompute
    end
    unless valid?
      restore_attributes
      return false
    end

    repaid = nil
    begin
      transaction do
        save!
        project.events.create!(actor: by, kind: :hours, visibility: :internal,
                               body: [ "Corrected from #{hours(was)}h to #{approved_hours}h: #{reason}",
                                       (UNIFIED_NOTE if unified_submitted?) ].compact.join("\n"))
        AdminAction.record(actor: by, target: project, action: "hour_review.correct",
                           changes: { "hour_review_id" => id, "reason" => reason, "member_reason" => member_reason,
                                      "approved_seconds" => { "from" => was, "to" => seconds },
                                      "unified_submitted" => unified_submitted?.presence }.compact)
        repaid = project.repay_round!(self, actor: by, reason: member_reason)
        Airtable::YswsRecord.patch_hours!(self) if exported?
      end
    rescue Airtable::Client::Error
      reload
      raise
    end
    Circuits::Settle.for_project(project)
    Notices.hours_corrected(self, from_hours: hours(was), repaid: repaid, reason: member_reason) if approved_seconds != was
    true
  end

  def correction_member_reason
    AdminAction.where(target: project, action: "hour_review.correct").order(:id).reverse_each
               .find { |action| action.details&.dig("hour_review_id") == id }&.details&.dig("member_reason")
  end

  def approved_hours = hours(approved_seconds)
  def tracked_hours = hours(tracked_seconds)
  def ai_hours = hours(window_ai_seconds)
  def computed_hours = hours(computed_seconds)
  def ai_deduction_hours = hours(ai_deduction_seconds)
  def art_hours = hours(window_art_seconds)
  def kept_art_hours = hours(kept_art_seconds)

  def ai_share = tracked_seconds.zero? ? 0.0 : (window_ai_seconds.to_f / tracked_seconds)

  # The most a reviewer may approve: everything else counted in full, plus the art the cap allows on top.
  def max_approvable_seconds
    rest = tracked_seconds - window_art_seconds
    rest + [ window_art_seconds, self.class.art_allowance(rest) ].min
  end

  def max_approvable_hours = hours(max_approvable_seconds)

  private

  def lowered? = persisted? && approved_seconds.to_i <= approved_seconds_in_database.to_i

  def approved_within_the_window
    if approved_seconds.to_i > tracked_seconds
      errors.add(:approved_seconds, "is more than the #{tracked_hours}h tracked this ship")
    elsif approved_seconds.to_i > max_approvable_seconds && !lowered?
      errors.add(:approved_seconds, "can't be more than #{max_approvable_hours}h. Art time can be at most " \
                                    "#{(ART_SHARE * 100).to_i}% of the approved hours.")
    end
  end
end
