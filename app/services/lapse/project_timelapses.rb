# frozen_string_literal: true

module Lapse
  # Every timelapse Lapse has tied to one of the project's Hackatime projects. Lapse keys them by
  # Hackatime id, so a participant without one has none. The owner's own Lapse token brings
  # unlisted ones along.
  class ProjectTimelapses
    Result = Data.define(:timelapses, :error) do
      def ok? = error.nil?
    end

    def self.call(project) = new(project).call

    def initialize(project)
      @project = project
      @user = project.user
    end

    def call
      return Result.new(timelapses: [], error: nil) if user.hackatime_user_id.blank? || names.empty?

      client = Client.new(access_token: user.lapse_connected? ? user.lapse_access_token : nil)
      found = names.flat_map do |name|
        client.timelapses_for_project(hackatime_user_id: user.hackatime_user_id, project_key: name)
      end
      Result.new(timelapses: found.uniq(&:id).sort_by(&:created_at).reverse, error: nil)
    rescue Client::Error => e
      Rails.logger.warn("[lapse] no timelapses for project #{project.id}: #{e.message}")
      Result.new(timelapses: [], error: e.message)
    end

    private

    attr_reader :project, :user

    def names = project.hackatime_links.map(&:hackatime_project_name)
  end
end
