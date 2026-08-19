# frozen_string_literal: true

class ApplicationJob < ActiveJob::Base
  # Anything a job did not handle itself, on its way out. Declared here and so
  # searched last: a `retry_on` or `discard_on` in a subclass is registered
  # later and wins, which is what should happen — this is the net under the
  # jobs that have no opinion, not a replacement for the ones that do.
  #
  # Re-raised, so the queue still sees a failed job and nothing here changes
  # whether it is retried.
  rescue_from(StandardError) do |error|
    ErrorReport.record(source: self.class.name, error: error, subject: error_subject)
    raise error
  end

  private

  # Jobs in this app take ids rather than records, so there is nothing to
  # attach a report to unless the job says otherwise. A job that wants its
  # report filed against something overrides this.
  def error_subject = nil
end
