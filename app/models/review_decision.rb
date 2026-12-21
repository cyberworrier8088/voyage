# frozen_string_literal: true

class ReviewDecision
  include ActiveModel::Model
  include Hours

  VERDICTS = %w[approve reject].freeze

  HARDWARE_COMPONENTS = {
    "pcb" => "Has a PCB",
    "cad" => "Has CAD or 3D-printed parts"
  }.freeze

  # `unless` names the case in which a check can be marked as not applying. `component` means the
  # check only applies when that HARDWARE_COMPONENTS key was picked, in place of a not-applicable box.
  HARDWARE_CHECKS = {
    "readme_render" => { label: "The README includes a render of the hardware", unless: nil },
    "bill_of_materials" => { label: "An itemised bill of materials is included, with a cost and a " \
                                    "description for every item", unless: nil },
    "render_picture" => { label: "A picture of the render is included", unless: nil },
    "schematic_picture" => { label: "A picture of the schematic (or wiring diagram) is included",
                             unless: "not a PCB project" },
    "pcb_files" => { label: "All the PCB files needed to make it are included", component: "pcb" },
    "firmware" => { label: "The firmware files are included",
                    unless: "needs no firmware to be used" },
    "cad_files" => { label: "The CAD files are in a modifiable format, such as STEP",
                     component: "cad" }
  }.freeze

  # Starting text for the user comment on a rejection; the reviewer can still edit it.
  REJECTION_TEMPLATES = {
    "no_readme" => { label: "No README",
                     text: "There's no README explaining what this project is or how to run it. " \
                           "Add one and reship." },
    "high_ai_use" => { label: "High AI use",
                       text: "This looks like it was built mostly by AI, with little of your own " \
                             "work on top of it. Add more of your own implementation and reship." },
    "tutorial" => { label: "Too close to a tutorial",
                    text: "This project follows a tutorial or template too closely, without enough " \
                          "original work added on top. Build out more of your own ideas and reship." },
    "broken_link" => { label: "Repo/demo link 404s",
                       text: "The repository or demo link doesn't load (404). Fix the link and reship." },
    "unlisted_video" => { label: "Demo video not public",
                          text: "Your demo video is unlisted or private. Demo videos have to be public: change " \
                                "its visibility to public and reship." }
  }.freeze

  AUTOMATED_HARDWARE_CHECKS = { "readme_render" => "readme_visual",
                                "bill_of_materials" => "hardware_bom", "pcb_files" => "hardware_pcb",
                                "firmware" => "hardware_firmware", "cad_files" => "hardware_cad" }.freeze
  AUTOMATED_REJECTIONS = { "no_readme" => %w[readme_present],
                           "broken_link" => %w[repo_public demo_reachable readme_links],
                           "unlisted_video" => %w[demo_video_public] }.freeze

  attr_accessor :project, :reviewer, :verdict, :message, :justification
  attr_accessor :approved_hours, :hours_justification, :alternate_tracking, :technical_features
  attr_writer :ai_reduced, :high_quality
  attr_writer :hardware_checks, :hardware_not_applicable, :hardware_override, :hardware_components

  validates :verdict, inclusion: { in: VERDICTS, message: "must be approve or reject" }

  validates :message, presence: {
    message: "is what the participant will read, so it cannot be blank"
  }
  validates :message, :justification, length: { maximum: 5_000 }

  validates :justification, presence: {
    message: "is the internal case for approving, and is required"
  }, if: :approving?

  validate :hours_must_be_within_the_window, if: :approving?
  validate :moved_hours_must_be_justified, if: :approving?
  validates :alternate_tracking, :technical_features, length: { maximum: 5_000 }
  validates :technical_features, presence: {
    message: "are needed: they fill the Specific Technical Features field in Airtable"
  }, if: :approving?
  # The unified export has a column for it, and the reviewer is the one person who can answer.
  validates :alternate_tracking, presence: {
    message: "is needed: no Hackatime project is linked so an alternative hour justification must be listed."
  }, if: -> { approving? && project && linked_names.none? }
  validate :hours_must_be_fetched, if: :approving?
  validate :timelapses_must_be_classified, if: :approving?
  validate :hardware_must_be_confirmed, if: :hardware_gated?
  validate :rejection_must_add_to_its_template, unless: :approving?

  validate :project_must_be_open
  validate :devlogs_must_be_answered
  validate :flagged_is_an_admins_to_decide
  validate :reviewer_must_be_a_reviewer
  validate :reviewer_must_not_own_it
  validate :claim_must_be_the_reviewers

  def approving? = verdict == "approve"

  def high_quality? = approving? && ActiveModel::Type::Boolean.new.cast(@high_quality)

  def ai_reduced? = @ai_reduced.nil? || ActiveModel::Type::Boolean.new.cast(@ai_reduced)

  def hardware_gated? = approving? && !!project&.hardware?

  def hardware_checked?(key) = boolean(@hardware_checks.to_h[key.to_s])

  def hardware_not_applicable?(key) = boolean(@hardware_not_applicable.to_h[key.to_s])

  def hardware_component?(key) = Array(@hardware_components).map(&:to_s).include?(key.to_s)

  # A hint beside the reviewer's own tick, never a tick: the automated check only sees file names.
  def automated_hardware_result(key)
    check_key = AUTOMATED_HARDWARE_CHECKS[key.to_s]
    check_key && check_results.find { |result| result.key == check_key }
  end

  def suggested_rejection?(key)
    AUTOMATED_REJECTIONS.fetch(key.to_s, []).any? { |check_key| check_results.any? { |r| r.key == check_key && r.failed? } }
  end

  def check_results = @check_results ||= project&.current_ship_snapshot&.check_run&.result_list || []

  # The box is only rendered for admins, but the param is checked against the reviewer rather than trusted to match.
  def hardware_overridden? = boolean(@hardware_override) && !!reviewer&.admin?

  def hardware_missing
    HARDWARE_CHECKS.reject do |key, check|
      hardware_checked?(key) ||
        (check[:unless] && hardware_not_applicable?(key)) ||
        (check[:component] && !hardware_component?(check[:component]))
    end.keys
  end

  def hardware_details
    return {} unless hardware_gated?

    checks = HARDWARE_CHECKS.keys.index_with do |key|
      check = HARDWARE_CHECKS[key]
      if hardware_checked?(key) then "confirmed"
      elsif check[:unless] && hardware_not_applicable?(key) then "not_applicable"
      elsif check[:component] && !hardware_component?(check[:component]) then "not_applicable"
      else "unconfirmed"
      end
    end
    { "hardware_checks" => checks, "hardware_components" => Array(@hardware_components),
      "hardware_override" => hardware_overridden? }
  end

  def hour_review
    return @hour_review if @hour_review

    # The art figure reads stored timelapse lengths, so they're brought up to date before the hours are worked out.
    LapseClassification.refresh_durations!(project, lapse_result.timelapses) if approving? && lapse_result.ok?
    @hour_review = project.next_hour_review(reviewer: reviewer, ai_reduced: ai_reduced?).tap do |review|
      review.approved_seconds = typed_seconds(review) || review.computed_seconds
      review.justification = hours_justification.presence
      review.alternate_tracking = alternate_tracking.presence
      review.technical_features = combined_technical_features
    end
  end

  # From the last approved round that is still standing; a reverted round's features were never accepted.
  def previous_technical_features
    return @previous_technical_features if defined?(@previous_technical_features)

    @previous_technical_features = project.hour_reviews.live.where.not(technical_features: nil)
                                          .newest_first.pick(:technical_features)
  end

  def combined_technical_features
    added = technical_features.to_s.strip.presence
    return added if previous_technical_features.blank? || added.nil?

    "#{previous_technical_features}\n\nNew in ship #{project.ship_history.size}: #{added}"
  end

  def default_seconds
    @default_seconds ||= HourReview.compute(
      tracked_seconds: hour_review.tracked_seconds, ai_seconds: hour_review.ai_seconds,
      art_seconds: hour_review.art_seconds
    )
  end

  def snapshot = project&.current_ship_snapshot

  def linked_names = snapshot ? snapshot.link_names : project.hackatime_links.map(&:hackatime_project_name)

  def save
    return false unless valid?

    if approving?
      project.approve!(reviewer: reviewer, message: message, justification: justification,
                       hours: hour_review, high_quality: high_quality?, details: hardware_details)
    else
      project.reject!(reviewer: reviewer, reason: message)
    end

    true
  rescue ActiveRecord::RecordInvalid => e
    # Usually a lost race (Project#decide! checks under a lock), but check rather than assume.
    errors.add(:base, if project.reload.decidable?
      e.record.errors.full_messages.to_sentence.presence || "That couldn't be saved."
    else
      "This submission has already been reviewed."
    end)
    false
  end

  # The box shows hours rounded to a hundredth, so typing that figure back is snapped to the real seconds value it rounds from, rather than taken literally.
  def typed_seconds(review)
    return nil if approved_hours.blank?

    seconds = (approved_hours.to_f * 3600).round
    # The maximum comes before tracked: the two can share a hundredth, and only the maximum can be approved.
    return review.computed_seconds if same_hundredth?(seconds, review.computed_seconds)
    return review.max_approvable_seconds if same_hundredth?(seconds, review.max_approvable_seconds)
    return review.tracked_seconds if same_hundredth?(seconds, review.tracked_seconds)

    seconds
  end

  private

  def same_hundredth?(one, other) = hours(one) == hours(other)

  def boolean(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  def hardware_must_be_confirmed
    return if hardware_overridden?

    left = hardware_missing.size
    return if left.zero?

    errors.add(:hardware_checks, "must all be confirmed (or marked as not applying) before a " \
                                 "hardware submission is approved: #{left} " \
                                 "#{'check'.pluralize(left)} left")
  end

  def hours_must_be_within_the_window
    return if project.blank?
    return if approved_hours.blank?

    if approved_hours.to_s !~ /\A\d+(\.\d+)?\z/
      errors.add(:approved_hours, "has to be a number of hours")
    elsif hour_review.approved_seconds > hour_review.tracked_seconds
      errors.add(:approved_hours,
                 "is more than the #{hour_review.tracked_hours}h tracked since the last ship")
    elsif hour_review.approved_seconds > hour_review.max_approvable_seconds
      errors.add(:approved_hours, "can't be more than #{hour_review.max_approvable_hours}h. Art time can be at most " \
                                  "#{(HourReview::ART_SHARE * 100).to_i}% of the approved hours.")
    end
  end

  # An unfetched snapshot reads as 0h, which must not be approved by accident.
  def hours_must_be_fetched
    return if project.blank? || linked_names.none?
    return if snapshot&.fetched? && snapshot.art_figures_fetched?

    errors.add(:base, "The Hackatime hours for this ship haven't been fetched" \
                      "#{snapshot&.failed? ? " (#{snapshot.fetch_error})" : ""}. Fetch them first.")
  end

  # Art time is capped, so an untagged timelapse could hide art. Lapse being down blocks the approval for the same reason.
  def timelapses_must_be_classified
    return if project.blank? || snapshot.blank?

    result = lapse_result
    unless result.ok?
      return errors.add(:base, "Couldn't reach Lapse to check the timelapse tags (#{result.error}). Try again.")
    end

    ids = result.timelapses.select { |timelapse| snapshot.window.cover?(timelapse.created_at) }.map(&:id)
    untagged = ids.size - LapseClassification.where(project: project, lapse_id: ids).count
    return if untagged.zero?

    errors.add(:base, "#{untagged} #{"timelapse".pluralize(untagged)} in this ship " \
                      "#{untagged == 1 ? "isn't" : "aren't"} tagged. Tag them in the Lapses tab.")
  end

  def lapse_result = @lapse_result ||= Lapse::ProjectTimelapses.call(project)

  def moved_hours_must_be_justified
    return if project.blank?
    return if hour_review.approved_seconds == default_seconds
    return if hours_justification.present?

    errors.add(:hours_justification, "is needed when the approved hours are changed")
  end

  def project_must_be_open
    return if project&.decidable?

    errors.add(:base, "Only a submission waiting for review can be decided.")
  end

  # Approving the submission pays out its devlogs, so a pending one left unanswered would get paid without anyone deciding to.
  def devlogs_must_be_answered
    return if project.blank?

    waiting = project.devlogs_awaiting_review.count
    return if waiting.zero?

    errors.add(:base, "#{waiting} #{'devlog'.pluralize(waiting)} written since the last ship " \
                      "#{waiting == 1 ? 'is' : 'are'} still waiting on an answer. Count them or " \
                      "reject them first.")
  end

  def flagged_is_an_admins_to_decide
    return unless project&.flagged?
    return if reviewer&.admin? || project.tagged_since_flag?(reviewer)

    errors.add(:base, "This submission has been flagged. Only an admin, or a reviewer an admin tags, can decide it.")
  end

  def reviewer_must_be_a_reviewer
    return if reviewer&.can_review?

    errors.add(:base, "You're not a reviewer.")
  end

  def rejection_must_add_to_its_template
    return unless REJECTION_TEMPLATES.each_value.any? { |template| template[:text] == message.to_s.squish }

    errors.add(:base, "Add what this member needs to change before you send this rejection.")
  end

  # Super admins are exempt from the self-review ban so somebody can always finish a submission nobody else can reach.
  def reviewer_must_not_own_it
    return unless project && reviewer
    return unless project.user_id == reviewer.id
    return if reviewer.can_review_own_work?

    errors.add(:base, "You can't review your own submission.")
  end

  # An unclaimed or expired claim passes: nothing makes a reviewer open the page before posting.
  def claim_must_be_the_reviewers
    return unless project && reviewer && project.claimed_by_other?(reviewer)

    errors.add(:base, "#{project.claimed_by.display_name} is reviewing this for #{project.claim_time_left}.")
  end
end
