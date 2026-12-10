# frozen_string_literal: true

# Without this, a reviewer could approve against hours from whenever the submission was last saved
# rather than shipped.
class HackatimeRefreshJob < ApplicationJob
  INTERVAL = 10.minutes

  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  # Page views: one refresh per project per interval, behind ship and review refreshes in the queue.
  def self.enqueue_for_view(project)
    return unless project.user.hackatime_connected? && project.hackatime_links.any?
    return unless Rails.cache.write("hackatime-refresh:#{project.id}", true, expires_in: INTERVAL, unless_exist: true)

    set(priority: 10).perform_later(project.id, report: false)
  end

  # A Hackatime outage would otherwise send one Sentry event per page view.
  def perform(project_id, report: true)
    project = Project.including_deleted.find(project_id)
    return unless project.user.hackatime_connected?

    result = Hackatime::Refresher.call(project)
    return if result.ok? || !report

    Sentry.capture_message(result.error, extra: { project_id: project.id })
  end
end
