# frozen_string_literal: true

module Fraud
  class Submitter
    # The first ship keeps the id every earlier submission used; each reship is its own Telescreen project with its own outcome.
    # A ship sent again after its Telescreen project was deleted gets a new id, since the docs don't say a deleted one is reusable.
    def self.external_id(project)
      snapshot = project.current_ship_snapshot
      first = project.ship_snapshots.minimum(:id)
      id = snapshot.nil? || snapshot.id == first ? "voyage-#{project.id}" : "voyage-#{project.id}-#{snapshot.id}"
      withdrawn = snapshot ? project.withdrawals_since(snapshot.created_at) : 0
      withdrawn.positive? ? "#{id}-w#{withdrawn}" : id
    end

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
    end

    def call
      return skip("Telescreen is not configured") unless Client.configured?
      return skip("the ship was rejected before it was sent") if project.rejected?
      return hold("there is no code or demo link to send") if code_url.blank?
      if submitter.blank?
        Sentry.capture_message("Project has no Hackatime id, so it cannot be sent for its integrity check",
                               extra: { project_id: project.id, user_id: project.user_id })
        return hold("the owner has no Hackatime id to identify them with")
      end
      # Telescreen answers 400 without them, since none of the time could be credited.
      return hold("no Hackatime projects are linked") if hackatime_projects.empty?

      id = Client.new.create_project(
        name: project.title,
        code_url: code_url,
        demo_url: project.demo_url.presence,
        submitter: submitter,
        hackatime_projects: hackatime_projects,
        window: window,
        external_id: self.class.external_id(project)
      )

      project.integrity_check_sent!(id)
      id
    rescue Client::Error => e
      # Never fatal to the ship: a missed integrity check is admin-chaseable, a failed ship isn't.
      Rails.logger.warn("[fraud] could not send project #{project.id}: #{e.message}")
      Sentry.capture_exception(e, extra: { project_id: project.id })
      hold("Telescreen could not be reached (#{e.message.truncate(200)})")
    end

    private

    attr_reader :project

    def code_url = project.repo_url.presence || project.demo_url.presence

    def hackatime_projects
      @hackatime_projects ||= project.hackatime_links.map(&:hackatime_project_name).compact_blank.uniq
    end

    # Without a window every reship is credited the whole event window, repeating the earlier ships' hours.
    # Sent to the second, and Telescreen answers 400 unless the start is before the end.
    def window
      snapshot = project.current_ship_snapshot
      return unless snapshot && snapshot.window_end_at - snapshot.window_start_at >= 1

      { start: snapshot.window_start_at.utc.iso8601, end: snapshot.window_end_at.utc.iso8601 }
    end

    # The Hackatime id is the identifier that guarantees Telescreen can find the account to credit.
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
