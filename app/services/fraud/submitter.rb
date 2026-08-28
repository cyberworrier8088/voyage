# frozen_string_literal: true

module Fraud
  # Sends one submission to Joe for its integrity check.
  #
  # Called on every ship and reship. Joe deduplicates on
  # `organizerPlatformId`, so a reship stays the same project over there
  # instead of becoming a second submission.
  class Submitter
    # Prefixed and stable across reships — the bare id belongs to our own id
    # space, not Joe's (shared across every programme).
    def self.platform_id(project) = "voyage-#{project.id}"

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
    end

    def call
      return skip("Joe is not configured") unless Client.configured?
      return skip("no code or demo link to send") if code_link.blank?
      if submitter.blank?
        # Reported to the dashboard, not just logged: without a Hackatime id
        # the reward stays held until an admin connects the account or
        # decides by hand.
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
      # Never fatal to the ship — a missed integrity check is admin-chaseable,
      # a failed ship isn't.
      Rails.logger.warn("[fraud] could not send project #{project.id}: #{e.message}")
      ErrorReport.record(source: "Fraud::Submitter", error: e, subject: project)
      nil
    end

    private

    attr_reader :project

    # Joe requires a code link; falls back to demo link when there's no repo.
    def code_link = project.repo_url.presence || project.demo_url.presence

    # Joe answers 400 "Submitter must have a Hackatime account" for anyone
    # without a Hackatime id, which used to be a silent dead end (reward held,
    # nobody notices). Refused here instead, where the reason lands on record.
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
