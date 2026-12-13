# frozen_string_literal: true

module Webhooks
  # The only inbound route in the app. Telescreen signs the body; without a signing secret, a token in the path is checked.
  class FraudController < ActionController::Base
    include Throttling

    SIGNATURE_TOLERANCE = 5.minutes.to_i

    skip_forgery_protection

    # Runs before the token check so a guessing flood is bounded by the rate limit itself.
    throttle to: 300, within: 1.minute, with: -> { head :too_many_requests }

    before_action :require_webhook_token!
    before_action :require_signature!

    def outcome
      return head :ok unless %w[outcome.set outcome.cleared].include?(params[:event])
      return head :ok if params[:projectId].blank?

      project = Project.including_deleted.find_by(fraud_project_id: params[:projectId])
      unless project
        Rails.logger.warn("[fraud] #{params[:event]} for unknown project #{params[:projectId]}")
        return head :ok
      end

      params[:event] == "outcome.set" ? apply(project) : clear(project)
      head :ok
    end

    private

    # Telescreen retries anything that is not a 2xx for about 45 hours, so this answers 200 to anything understood.
    # The checks and the write are locked so two deliveries for one project apply one after the other, not on the same stale read.
    def apply(project)
      outcome = params.fetch(:outcome) { {} }
      unless outcome.respond_to?(:[])
        Rails.logger.warn("[fraud] outcome param was #{outcome.class}, ignoring")
        return
      end

      unless %w[approved rejected].include?(outcome[:status])
        Rails.logger.warn("[fraud] outcome status #{outcome[:status].inspect} for #{params[:projectId]}, ignoring")
        return
      end

      passed = outcome[:status] == "approved"
      reviewed_at = parse_time(outcome[:reviewedAt])
      deflate = passed ? deflate_seconds(outcome) : 0

      stored = project.with_lock do
        next false unless current_check?(project)
        next false if older_than_stored?(project, reviewed_at)
        # A deduction an admin already approved reads as passed, so a redelivery compares the hours too.
        next false if decided?(project) && !project.integrity_failed? == passed &&
                      project.integrity_deflate_seconds.to_i == deflate

        project.store_integrity!(
          passed: passed,
          trust_score: outcome[:trustScore].presence&.to_i,
          reason: outcome[:reason].presence,
          at: reviewed_at,
          deflate_seconds: deflate
        )
        true
      end

      # Payout, Slack notices and flagging call out to other services, so they run after the lock is released.
      project.apply_integrity!(passed: passed) if stored
    end

    # A reward already paid stays paid: the decision is open again, and a rejection that follows removes it.
    def clear(project)
      cleared_at = parse_time(params[:clearedAt])

      project.with_lock do
        next unless current_check?(project) && decided?(project)
        next if older_than_stored?(project, cleared_at)

        project.clear_integrity!(at: cleared_at)
      end
    end

    # A reship clears the id, so an event for the previous check no longer matches.
    def current_check?(project) = project.fraud_project_id == params[:projectId].to_s

    def decided?(project) = project.integrity_passed? || project.integrity_failed? || project.integrity_deduction_pending?

    # Review fields are keyed by the field's key, hours fields as a number of hours; a blank field is absent.
    def deflate_seconds(outcome)
      key = Rails.application.config.fraud.deflate_field
      fields = outcome[:reviewFields]
      return 0 if key.blank? || !fields.respond_to?(:[])

      value = Float(fields[key].to_s, exception: false).to_f
      # Capped so a typo can't overflow the integer column; no ship has anywhere near 10,000 hours.
      value.positive? && value.finite? ? (value.clamp(0, 10_000) * 3600).round : 0
    end

    # Retries can deliver events out of order.
    def older_than_stored?(project, time)
      time.present? && project.integrity_checked_at.present? && time < project.integrity_checked_at
    end

    def parse_time(value)
      value.present? ? Time.zone.parse(value.to_s) : nil
    rescue ArgumentError
      nil
    end

    def require_webhook_token!
      # FRAUD_WEBHOOK_DISABLED refuses everything, valid token or not.
      return head :unauthorized if Rails.application.config.fraud.webhook_disabled
      # With a signing secret the signature is the whole check, so the URL carries no token.
      return if Rails.application.config.fraud.webhook_secret.present?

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

    def require_signature!
      secret = Rails.application.config.fraud.webhook_secret
      return if secret.blank?

      timestamp = request.headers["X-Robert-Timestamp"].to_s
      return head :unauthorized unless timestamp.match?(/\A\d+\z/)
      return head :unauthorized if (Time.current.to_i - timestamp.to_i).abs > SIGNATURE_TOLERANCE

      expected = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', secret, "#{timestamp}.#{request.raw_post}")}"
      return if ActiveSupport::SecurityUtils.secure_compare(request.headers["X-Robert-Signature"].to_s, expected)

      head :unauthorized
    end
  end
end
