# frozen_string_literal: true

module Webhooks
  # Joe calling back with the outcome of an integrity check.
  #
  # The only inbound route in the app, and it is unauthenticated in the usual
  # sense: there is no session and no signed_in user. Joe signs nothing, so the
  # secret is a token in the URL it is configured to call.
  #
  # Delivery is fire-and-forget on Joe's side — no retries — so this answers
  # 200 to anything it has understood, including a payload for a project this
  # app has never heard of. A non-2xx would not bring the message back.
  class FraudController < ActionController::Base
    # No session, no CSRF token, no onboarding gate, and no browser check: this
    # is not a browser.
    skip_forgery_protection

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
      outcome = params.fetch(:outcome, {})
      passed = outcome[:status] == "approved"
      return if project.integrity_checked_at.present? && project.integrity_passed? == passed

      project.record_integrity!(
        passed: passed,
        trust_score: outcome[:trustScore].presence&.to_i,
        reason: outcome[:reason].presence,
        at: parse_time(outcome[:reviewedAt])
      )
    end

    def parse_time(value) = value.present? ? Time.zone.parse(value.to_s) : nil

    # The token is the fraud API key unless FRAUD_WEBHOOK_TOKEN overrides it,
    # so an app configured to call Joe is already configured to be called back.
    # With neither set the route is open, which is only right in development.
    def require_webhook_token!
      expected = Rails.application.config.fraud.webhook_token
      return if expected.blank?
      return if ActiveSupport::SecurityUtils.secure_compare(params[:token].to_s, expected)

      head :unauthorized
    end
  end
end
