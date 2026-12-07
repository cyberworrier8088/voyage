# frozen_string_literal: true

# Safe to run twice: Telescreen deduplicates on the external id, and Project#integrity_check_sent! only ever
# moves an unchecked submission to pending.
class FraudSubmissionJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(project_id)
    project = Project.including_deleted.find(project_id)
    Fraud::Submitter.call(project)
  end
end
