# frozen_string_literal: true

module Webhooks
  # The only inbound route in the app, unauthenticated; Joe signs nothing, only sends a secret token.
  class FraudController < ActionController::Base
    include Throttling

    skip_forgery_protection

    # Runs before the token check so a guessing flood is bounded by the rate limit itself.
    throttle to: 300, within: 1.minute, with: -> { head :too_many_requests }

    before_action :require_webhook_token!

    def outcome
      return head :ok unless params[:event] == "outcome.set"
      return head :ok if params[:projectId].blank?

      project = Project.including_deleted.find_by(fraud_project_id: params[:projectId])
      unless project
        Rails.logger.warn("[fraud] outcome for unknown project #{params[:projectId]}")
        return head :ok
      end

      apply(project)
      head :ok
    end

    private

    # Delivery from Joe is fire-and-forget with no retries, so this always answers 200 to anything understood.
    def apply(project)
      outcome = params.fetch(:outcome) { {} }
      unless outcome.respond_to?(:[])
        Rails.logger.warn("[fraud] outcome param was #{outcome.class}, ignoring")
        return
      end

      passed = outcome[:status] == "approved"
      reviewed_at = parse_time(outcome[:reviewedAt])

      if project.integrity_checked_at.present?
        # Don't let a delayed redelivery of an older payload override a newer decision.
        return if reviewed_at.present? && reviewed_at < project.integrity_checked_at
        return if project.integrity_passed? == passed
      end

      project.record_integrity!(
        passed: passed,
        trust_score: outcome[:trustScore].presence&.to_i,
        reason: outcome[:reason].presence,
        at: reviewed_at
      )
    end

    def parse_time(value)
      value.present? ? Time.zone.parse(value.to_s) : nil
    rescue ArgumentError
      nil
    end

    def require_webhook_token!
      # FRAUD_WEBHOOK_DISABLED refuses everything, valid token or not.
      return head :unauthorized if Rails.application.config.fraud.webhook_disabled

      expected = Rails.application.config.fraud.webhook_token
      return if expected.present? &&
                ActiveSupport::SecurityUtils.secure_compare(supplied_token, expected)

      # Blank token only allowed outside production; the initializer refuses to boot production without one.
      return if expected.blank? && !Rails.env.production?

      head :unauthorized
    end

    def supplied_token
      request.headers["X-Webhook-Token"].to_s
    end
  end
end
