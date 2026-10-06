# frozen_string_literal: true

module Review
  class UnifiedReviewsController < BaseController
    before_action :require_admin!
    before_action :set_review, except: :index

    TABS = %w[awaiting submitted returned reverted].freeze

    def index
      @tab = params[:tab].presence_in(TABS) || "awaiting"
      @counts = tab_counts
      @reviews = paginate(scope_for(@tab).newest_first.includes(:reviewer, project: :user))
      @stats = reviewer_stats if params[:stats].present?
    end

    def show
      @revertible = !@review.reverted? && current_round?
      @record = Airtable::YswsRecord.fetch(@review)
      @web_url = begin
        @record.web_url
      rescue Airtable::Client::Error
        nil
      end
    rescue Airtable::Client::Error => e
      @airtable_error = e.message
    end

    def submit
      return redirect_to review_unified_review_path(@review),
                         alert: "A reverted round cannot be submitted." if @review.reverted?
      return redirect_to review_unified_review_path(@review),
                         alert: "This round was already submitted." if @review.unified_submitted?

      Airtable::YswsRecord.submit!(@review)
      @review.update!(unified_submitted_at: Time.current, unified_submitted_by_id: current_user.id)
      AdminAction.record(actor: current_user, target: @review.project,
                         action: "unified_review.submit",
                         changes: { "hour_review_id" => @review.id })
      redirect_to review_unified_review_path(@review), notice: "Submitted to the Unified DB."
    rescue Airtable::Client::Error
      redirect_to review_unified_review_path(@review),
                  alert: "Airtable could not be updated, so nothing was submitted. Try again."
    end

    def revert
      reason = params[:reason].to_s.strip
      return redirect_to review_unified_review_path(@review),
                         alert: "A revert needs a reason; the submitter reads it." if reason.blank?
      return redirect_to review_unified_review_path(@review),
                         alert: "That reason is too long." if reason.length > 2_000

      unless current_round?
        return redirect_to review_unified_review_path(@review),
                           alert: "Only the latest approved round can be reverted."
      end

      remove = ActiveModel::Type::Boolean.new.cast(params[:remove_airtable])
      if @review.project.revert!(actor: current_user, reason: reason, remove_airtable: remove)
        if remove
          redirect_to review_project_path(@review.project),
                      notice: "Approval reverted and its YSWS record deleted; the submitter has the reason."
        else
          redirect_to review_unified_review_path(@review),
                      notice: "Approval reverted; the submitter has the reason."
        end
      else
        redirect_to review_unified_review_path(@review),
                    alert: "This approval was already reverted."
      end
    rescue Airtable::Client::Error
      redirect_to review_unified_review_path(@review),
                  alert: "The Airtable record could not be deleted, so nothing was reverted. Try again."
    end

    def return_review
      reason = params[:reason].to_s.strip
      return redirect_to review_unified_review_path(@review),
                         alert: "A return needs a reason; the reviewer reads it." if reason.blank?
      return redirect_to review_unified_review_path(@review),
                         alert: "That reason is too long." if reason.length > 2_000
      return redirect_to review_unified_review_path(@review),
                         alert: "This round is already returned." if @review.open_return

      review_return = ReviewReturn.create!(hour_review: @review, requested_by: current_user,
                                           reason: reason)
      @review.project.events.create!(actor: current_user, kind: :returned,
                                     visibility: :internal, body: reason,
                                     details: { "hour_review_id" => @review.id })
      Notices.review_returned(review_return)
      redirect_to review_unified_review_path(@review), notice: "Returned to the reviewer."
    rescue ActiveRecord::RecordNotUnique
      # Two admins (or a double-click) raced past the open_return check.
      redirect_to review_unified_review_path(@review), alert: "This round is already returned."
    end

    def correct_hours
      reason = params[:reason].to_s.strip
      hours = params[:approved_hours].to_s.strip
      return redirect_to review_unified_review_path(@review),
                         alert: "A correction needs a reason." if reason.blank?
      return redirect_to review_unified_review_path(@review),
                         alert: "That reason is too long." if reason.length > 2_000
      return redirect_to review_unified_review_path(@review),
                         alert: "The hours have to be a number." unless hours.match?(/\A\d+(\.\d+)?\z/)
      return redirect_to review_unified_review_path(@review),
                         alert: "A reverted or submitted round cannot be corrected." unless @review.correctable?

      if @review.correct_hours!(seconds: (hours.to_f * 3600).round, by: current_user, reason: reason)
        redirect_to review_unified_review_path(@review), notice: "Hours corrected, in Airtable too."
      else
        redirect_to review_unified_review_path(@review),
                    alert: @review.errors.full_messages.to_sentence.presence || "That could not be saved."
      end
    rescue Airtable::Client::Error
      redirect_to review_unified_review_path(@review),
                  alert: "Airtable could not be updated, so nothing was changed. Try again."
    end

    def message
      text = params[:text].to_s.strip
      return redirect_to review_unified_review_path(@review),
                         alert: "Write the message first." if text.blank?
      return redirect_to review_unified_review_path(@review),
                         alert: "That message is too long." if text.length > 2_000

      to_reviewer = params[:recipient] == "reviewer"
      recipient = to_reviewer ? @review.reviewer : @review.project.user
      return redirect_to review_unified_review_path(@review),
                         alert: "This round has no reviewer on record." if recipient.nil?

      Notices.unified_message(recipient, text: text, project: @review.project,
                              to_reviewer: to_reviewer)
      @review.project.events.create!(actor: current_user, kind: :commented,
                                     visibility: :internal,
                                     body: "[to the #{to_reviewer ? 'reviewer' : 'submitter'}] #{text}")
      redirect_to review_unified_review_path(@review), notice: "Message sent."
    end

    private

    def set_review
      @review = HourReview.where.not(airtable_record_id: nil)
                          .includes(:reviewer, project: :user).find(params[:id])
    end

    def exported = HourReview.where.not(airtable_record_id: nil)

    def scope_for(tab)
      case tab
      when "submitted" then exported.where.not(unified_submitted_at: nil)
      when "returned" then exported.where(id: ReviewReturn.open.select(:hour_review_id))
      when "reverted" then exported.reverted
      else
        exported.live.where(unified_submitted_at: nil)
                .where.not(id: ReviewReturn.open.select(:hour_review_id))
      end
    end

    def tab_counts = TABS.index_with { |tab| scope_for(tab).count }

    # Revert anchors on the project, so it only makes sense from the round that produced the standing approval.
    def current_round? = @review.id == @review.project.hour_reviews.live.newest_first.pick(:id)

    def reviewer_stats
      approvals = ProjectEvent.where(kind: :approved).group(:actor_id).count
      rejections = ProjectEvent.where(kind: :rejected).group(:actor_id).count
      reverted = HourReview.reverted.group(:reviewer_id).count
      returns = ReviewReturn.joins(:hour_review).group("hour_reviews.reviewer_id").count
      open_returns = ReviewReturn.open.joins(:hour_review).group("hour_reviews.reviewer_id").count

      User.reviewers.order(:name).map do |reviewer|
        { reviewer: reviewer,
          approved: approvals.fetch(reviewer.id, 0),
          rejected: rejections.fetch(reviewer.id, 0),
          reverted: reverted.fetch(reviewer.id, 0),
          returned: returns.fetch(reviewer.id, 0),
          open_returns: open_returns.fetch(reviewer.id, 0) }
      end.sort_by { |row| -(row[:approved] + row[:rejected]) }
    end
  end
end
