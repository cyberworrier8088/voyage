# frozen_string_literal: true

# Takes the id as an argument because a reship clears it from the project before this runs.
class FraudWithdrawalJob < ApplicationJob
  queue_as :default

  retry_on Fraud::Client::Error, attempts: 5, wait: :polynomially_longer

  def perform(project_id, fraud_project_id, signed_off_by)
    return unless Fraud::Client.configured?

    begin
      Fraud::Client.new.delete_project(fraud_project_id, signed_off_by: signed_off_by)
    rescue Fraud::Client::Refused => e
      # 404: an earlier attempt deleted it before its response was lost. 409: a fraud reviewer claimed or scored it.
      raise if e.status == 429 || e.status >= 500

      unless e.status == 404
        Rails.logger.warn("Telescreen refused withdrawing #{fraud_project_id}: #{e.message}") unless e.status == 409
        return
      end
    end
    Project.including_deleted.find_by(id: project_id)&.integrity_check_withdrawn!(fraud_project_id)
  end
end
