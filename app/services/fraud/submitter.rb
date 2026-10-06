# frozen_string_literal: true

module Fraud
  class Submitter
    # The first ship keeps the id every earlier submission used; each reship is its own Joe project with its own outcome.
    def self.platform_id(project)
      snapshot = project.current_ship_snapshot
      first = project.ship_snapshots.minimum(:id)
      return "voyage-#{project.id}" if snapshot.nil? || snapshot.id == first

      "voyage-#{project.id}-#{snapshot.id}"
    end

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
    end

    def call
      return skip("Joe is not configured") unless Client.configured?
      return hold("there is no code or demo link to send") if code_link.blank?
      if submitter.blank?
        Sentry.capture_message("Project has no Hackatime id, so it cannot be sent for its integrity check",
                               extra: { project_id: project.id, user_id: project.user_id })
        return hold("the owner has no Hackatime id to identify them with")
      end

      id = Client.new.create_project(
        name: project.title,
        code_link: code_link,
        demo_link: project.demo_url.presence,
        submitter: submitter,
        hackatime_projects: project.hackatime_links.map(&:hackatime_project_name),
        organizer_platform_id: self.class.platform_id(project)
      )

      project.integrity_check_sent!(id)
      id
    rescue Client::Error => e
      # Never fatal to the ship: a missed integrity check is admin-chaseable, a failed ship isn't.
      Rails.logger.warn("[fraud] could not send project #{project.id}: #{e.message}")
      Sentry.capture_exception(e, extra: { project_id: project.id })
      hold("Joe could not be reached (#{e.message.truncate(200)})")
    end

    private

    attr_reader :project

    def code_link = project.repo_url.presence || project.demo_url.presence

    # Joe requires a Hackatime id, once a silent dead end; refused here instead, where the reason lands on record.
    def submitter
      return unless project.user.hackatime_user_id.present?

      { hackatimeId: project.user.hackatime_user_id.to_i }
    end

    def skip(reason)
      Rails.logger.info("[fraud] skipped project #{project.id}: #{reason}")
      nil
    end

    # The reward stays held while unchecked, so an admin has to look before anything is paid.
    def hold(reason)
      skip(reason)
      return nil if project.flagged? || !project.integrity_unchecked?

      project.flag!(actor: nil, body: "The integrity check could not be sent: #{reason}. " \
                                      "Check it by hand, then release the reward or revert.")
      nil
    end
  end
end
