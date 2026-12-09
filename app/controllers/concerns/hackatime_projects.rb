# frozen_string_literal: true

module HackatimeProjects
  extend ActiveSupport::Concern

  private

  # Uses `user`'s token, not the current viewer's, so admin edits see the submission owner's projects.
  def available_hackatime_projects(user = current_user)
    return [] unless user&.hackatime_connected?

    Rails.cache.fetch("hackatime-projects/#{user.id}/#{user.counting_start_on}",
                      expires_in: 5.minutes) do
      Hackatime::Client.new(user.hackatime_access_token)
                       .projects(start_date: user.counting_start_on)
    end
  rescue Hackatime::Client::Error => e
    Rails.logger.warn("Could not list Hackatime projects: #{e.message}")
    []
  end

  def hackatime_links_attributes_for(names, project:)
    existing = project&.persisted? ? project.hackatime_links.index_by(&:hackatime_project_name) : {}

    kept = names.map do |name|
      if (link = existing[name])
        { id: link.id, hackatime_project_name: name }
      else
        { hackatime_project_name: name }
      end
    end

    removed = existing.except(*names).values.map { |link| { id: link.id, _destroy: "1" } }

    kept + removed
  end

  def hackatime_names_from(permitted)
    Array(permitted.delete(:hackatime_project_names)).map { |n| n.to_s.strip }.reject(&:blank?).uniq
  end

  def project_params
    params.expect(project: [ :title, :description, :screenshot, :repo_url, :demo_url, :project_type,
                             { hackatime_project_names: [] } ]).then do |permitted|
      # A string here would be read as a signed blob id, which attaches someone else's upload.
      permitted.delete(:screenshot) unless permitted[:screenshot].is_a?(ActionDispatch::Http::UploadedFile)
      names = hackatime_names_from(permitted)
      permitted.merge(hackatime_links_attributes: hackatime_links_attributes_for(names, project: @project),
                      unknown_hackatime_project_names: unknown_hackatime_names(names, project: @project))
    end
  end

  # Only names being added are checked, so a Hackatime outage (an empty list) can't strip existing links.
  # Admin edits are exempt: they are audited, and may need a name the member's expired token can't list.
  def unknown_hackatime_names(names, project:)
    return [] if current_user.admin?

    existing = project&.persisted? ? project.hackatime_links.map { |link| link.hackatime_project_name.downcase } : []
    added = names.reject { |name| existing.include?(name.downcase) }
    return [] if added.empty?

    known = available_hackatime_projects(project&.user || current_user).map { |p| p.name.downcase }
    added.reject { |name| known.include?(name.downcase) }
  end
end
