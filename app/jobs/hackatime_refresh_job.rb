# frozen_string_literal: true

# Recounts a submission's Hackatime links, off the request that shipped it.
#
# Enqueued by Project#ship!. Refreshing is otherwise something the participant
# does from their own page, which means a submission can reach a reviewer with
# hours from whenever it was last saved. That was a display problem when the
# number was only read; it is the number a round is approved for now.
class HackatimeRefreshJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(project_id)
    project = Project.including_deleted.find(project_id)
    return unless project.user.hackatime_connected?

    result = Hackatime::Refresher.call(project)
    return if result.ok?

    # A silent failure here is how a reviewer ends up approving against hours
    # from whenever the submission was last saved. Same net as Fraud::Submitter:
    # handled failures get a report, not just a log line nobody reads.
    ErrorReport.record(source: self.class.name, message: result.error, subject: project)
  end
end
