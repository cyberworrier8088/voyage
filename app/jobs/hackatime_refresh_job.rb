# frozen_string_literal: true

# Without this, a reviewer could approve against hours from whenever the submission was last saved
# rather than shipped.
class HackatimeRefreshJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(project_id)
    project = Project.including_deleted.find(project_id)
    return unless project.user.hackatime_connected?

    result = Hackatime::Refresher.call(project)
    return if result.ok?

    Sentry.capture_message(result.error, extra: { project_id: project.id })
  end
end
