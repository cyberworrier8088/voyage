# frozen_string_literal: true

module Fraud
  class Submitter
    def self.platform_id(project) = "voyage-#{project.id}"

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
    end

    def call
      return skip("Joe is not configured") unless Client.configured?
      return skip("no code or demo link to send") if code_link.blank?
      if submitter.blank?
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
      # Never fatal to the ship: a missed integrity check is admin-chaseable, a failed ship isn't.
      Rails.logger.warn("[fraud] could not send project #{project.id}: #{e.message}")
      ErrorReport.record(source: "Fraud::Submitter", error: e, subject: project)
      nil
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
  end
end
