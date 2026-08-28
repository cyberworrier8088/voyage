# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  # Fallback error reporter; a subclass's own retry_on/discard_on is
  # registered later and takes priority. Re-raised so retry behavior is
  # unaffected.
  rescue_from(StandardError) do |error|
    ErrorReport.record(source: self.class.name, error: error, subject: error_subject)
    raise error
  end

  private

  # Override in a subclass to attach the error report to a specific record.
  def error_subject = nil
end
