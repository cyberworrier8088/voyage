# frozen_string_literal: true

module Webhooks
  # Joe calling back with the outcome of an integrity check.
  #
  # The only inbound route in the app, and it is unauthenticated in the usual
  # sense: there is no session and no signed_in user. Joe signs nothing, so the
  # secret is a token it is configured to send. It arrives as a path segment,
  # which WebhookTokenInPath moves into `X-Webhook-Token` before anything logs
  # it; either place is read here.
  #
  # Delivery is fire-and-forget on Joe's side, with no retries, so this answers
  # 200 to anything it has understood, including a payload for a project this
  # app has never heard of. A non-2xx would not bring the message back.
  class FraudController < ActionController::Base
    include Throttling

    # No session, no CSRF token, no onboarding gate, and no browser check: this
    # is not a browser.
    skip_forgery_protection

    # First, so a flood guessing the token is bounded by the limit rather than
    # by how fast the token check can run. Set high on purpose: Joe does not
    # retry, so a 429 is a lost outcome, and losing one to a burst of real
    # traffic would be worse than the brute-force it is here to blunt.
    throttle to: 300, within: 1.minute, with: -> { head :too_many_requests }

    before_action :require_webhook_token!

    def outcome
      return head :ok unless params[:event] == "outcome.set"

      project = Project.including_deleted.find_by(fraud_project_id: params[:projectId])
      unless project
        Rails.logger.warn("[fraud] outcome for unknown project #{params[:projectId]}")
        return head :ok
      end

      apply(project)
      head :ok
    end

    private

    # Idempotent on the project, which is what Joe asks for: the same outcome
    # twice is the second one doing nothing, and a changed outcome overwrites.
    def apply(project)
      outcome = params.fetch(:outcome) { {} }
      unless outcome.respond_to?(:[])
        Rails.logger.warn("[fraud] outcome param was #{outcome.class}, ignoring")
        return
      end

      passed = outcome[:status] == "approved"
      reviewed_at = parse_time(outcome[:reviewedAt])

      if project.integrity_checked_at.present?
        # A delayed redelivery of an older payload must not flip a newer
        # decision backwards.
        return if reviewed_at.present? && reviewed_at < project.integrity_checked_at
        # And the same answer twice is the second one doing nothing.
        return if project.integrity_passed? == passed
      end

      project.record_integrity!(
        passed: passed,
        trust_score: outcome[:trustScore].presence&.to_i,
        reason: outcome[:reason].presence,
        at: reviewed_at
      )
    end

    # Anything Joe sends here is a string off the wire, so a malformed date is
    # a missing date and not a 500. `record_integrity!` falls back to now.
    def parse_time(value)
      value.present? ? Time.zone.parse(value.to_s) : nil
    rescue ArgumentError
      nil
    end

    # The token is the fraud API key unless FRAUD_WEBHOOK_TOKEN overrides it,
    # so an app configured to call Joe is already configured to be called back.
    def require_webhook_token!
      # Off on purpose (FRAUD_WEBHOOK_DISABLED) refuses everything, valid token
      # or not: a deployment that is not expecting callbacks wants them refused.
      return head :unauthorized if Rails.application.config.fraud.webhook_disabled

      expected = Rails.application.config.fraud.webhook_token
      return if expected.present? &&
                ActiveSupport::SecurityUtils.secure_compare(supplied_token, expected)

      # A blank token means nobody has configured Joe. Locally that is the state
      # you develop in, so the route answers and the flow can be exercised
      # without a secret. In production it cannot happen: the initializer
      # refuses to boot without a token. Anything else is a route that pays out
      # rewards to whoever finds it.
      return if expected.blank? && !Rails.env.production?

      head :unauthorized
    end

    def supplied_token
      request.headers["X-Webhook-Token"].presence || params[:token].to_s
    end
  end
end
