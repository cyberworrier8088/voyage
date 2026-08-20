# frozen_string_literal: true

module Fraud
  # Sends one submission to Joe for its integrity check.
  #
  # Called on every ship and reship. Joe deduplicates on `organizerPlatformId`,
  # so a reship is the same project over there rather than a second one, which
  # is exactly what is wanted: one submission, one integrity history.
  class Submitter
    # Ours, and stable across reships. Prefixed rather than a bare id because
    # the id space belongs to this app and Joe's belongs to every programme.
    def self.platform_id(project) = "voyage-#{project.id}"

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
    end

    def call
      return skip("Joe is not configured") unless Client.configured?
      return skip("no code or demo link to send") if code_link.blank?
      return skip("no way to identify the submitter") if submitter.blank?

      created = Client.new.create_project(
        name: project.title,
        code_link: code_link,
        demo_link: project.demo_url.presence,
        submitter: submitter,
        hackatime_projects: project.hackatime_links.map(&:hackatime_project_name),
        organizer_platform_id: self.class.platform_id(project)
      )

      project.integrity_check_sent!(created.id)
      created
    rescue Client::Error => e
      # Never fatal to the ship: the participant has already pressed the
      # button, and a submission with no integrity check is one an admin can
      # chase, which is better than a failed ship.
      Rails.logger.warn("[fraud] could not send project #{project.id}: #{e.message}")
      # On the dashboard as well as in the log: a submission that never reached
      # Joe waits forever for a check nobody is running, and the only sign of
      # it otherwise is a reward that never lands.
      ErrorReport.record(source: "Fraud::Submitter", error: e, subject: project)
      nil
    end

    private

    attr_reader :project

    # Joe requires a code link. A demo is what a submission with no repository
    # has, and something to look at is worth more than a refused request.
    def code_link = project.repo_url.presence || project.demo_url.presence

    # Exactly one identifier, in the order of how reliably Joe can resolve it.
    def submitter
      user = project.user

      if user.slack_id.present?
        { slackId: user.slack_id }
      elsif user.hackatime_user_id.present?
        { hackatimeId: user.hackatime_user_id.to_i }
      elsif user.email.present?
        { email: user.email }
      end
    end

    def skip(reason)
      Rails.logger.info("[fraud] skipped project #{project.id}: #{reason}")
      nil
    end
  end
end
