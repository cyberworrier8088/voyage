# frozen_string_literal: true

# Takes the id as an argument because a reship clears it from the project before this runs.
class FraudWithdrawalJob < ApplicationJob
  queue_as :default

  # 404: already gone. 409: a fraud reviewer claimed or scored it, so it stays and its outcome still arrives.
  KEPT = [ 404, 409 ].freeze

  retry_on Fraud::Client::Error, attempts: 5, wait: :polynomially_longer

  def perform(project_id, fraud_project_id, signed_off_by)
    return unless Fraud::Client.configured?

    Fraud::Client.new.delete_project(fraud_project_id, signed_off_by: signed_off_by)
    Project.including_deleted.find_by(id: project_id)&.integrity_check_withdrawn!(fraud_project_id)
  rescue Fraud::Client::Refused => e
    raise unless KEPT.include?(e.status)
  end
end
