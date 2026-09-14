# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  # A subclass's own retry_on/discard_on is registered later and takes priority; re-raised so retry is unaffected.
  rescue_from(StandardError) do |error|
    ErrorReport.record(source: self.class.name, error: error, subject: error_subject)
    raise error
  end

  private

  def error_subject = nil
end
