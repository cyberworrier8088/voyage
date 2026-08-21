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
      if submitter.blank?
        # On the dashboard, not only in the log: without a Hackatime id this
        # submission can never be checked, so the reward stays held until an
        # admin either connects the account for the user or decides by hand.
        ErrorReport.record(source: "Fraud::Submitter",
                           message: "#{project.user.display_name} has no Hackatime id, " \
                                    "so #{project.title.inspect} cannot be sent for its " \
                                    "integrity check",
                           subject: project)
        return skip("no Hackatime id to identify the submitter with")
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

    # Exactly one identifier, and for this event it has to be a Hackatime one:
    # Joe answers 400 "Submitter must have a Hackatime account" to anything
    # else, which used to be a silent dead end — the submission shipped, the
    # check never ran, and the reward sat held until an admin noticed. A user
    # with no Hackatime id is now refused here, where the reason is on the
    # record, rather than over there, where it is a 400 nobody reads.
    def submitter
      return unless project.user.hackatime_user_id.present?

      { hackatimeId: project.user.hackatime_user_id.to_i }
    end

    def skip(reason)
      Rails.logger.info("[fraud] skipped project #{project.id}: #{reason}")
      nil
    end
  end
end
