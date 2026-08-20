# frozen_string_literal: true

# Hands a shipped submission to Joe, off the request that shipped it.
#
# Enqueued by Project#ship!. Safe to run twice: Joe deduplicates on the
# platform id, and Project#integrity_check_sent! only ever moves an unchecked
# submission to pending.
class FraudSubmissionJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(project_id)
    project = Project.including_deleted.find(project_id)
    Fraud::Submitter.call(project)
  end
end
