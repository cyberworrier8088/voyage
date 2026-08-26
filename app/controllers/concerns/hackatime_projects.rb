# frozen_string_literal: true

# The list of Hackatime project names somebody can tick, and what the form
# sends back. Shared by the participant's own submission form, the frame that
# swaps in after the handshake, and the admin edit page, which does the same
# two things for somebody else's submission.
module HackatimeProjects
  extend ActiveSupport::Concern

  private

  # An empty list rather than an error when Hackatime is having a bad day: it
  # reads as "nothing logged yet", which is the truth often enough, and the
  # form still works because the field falls back to free text.
  #
  # Cached briefly: this runs on every render of the submission form, retries
  # included, and each one was a blocking round-trip. A name ticked in the last
  # few minutes is all the freshness a checkbox list needs.
  #
  # The token belongs to the owner of the submission, not to whoever is looking
  # at it: an admin editing somebody else's links has to see that person's
  # projects.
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

  # The form submits a flat list of checked names. Surviving links are kept by
  # id rather than rebuilt, so their cached seconds are not thrown away.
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

  # The checked names, cleaned up: blanks dropped, whitespace trimmed, no
  # duplicates.
  def hackatime_names_from(permitted)
    Array(permitted.delete(:hackatime_project_names)).map { |n| n.to_s.strip }.reject(&:blank?).uniq
  end

  # The submission fields both the participant's form and the admin edit form
  # take, with the checked Hackatime names turned into nested link attributes.
  # One copy: the two forms accept exactly the same fields and differ only in
  # who is holding the pen.
  def project_params
    params.expect(project: [ :title, :description, :screenshot, :repo_url, :demo_url,
                             { hackatime_project_names: [] } ]).then do |permitted|
      names = hackatime_names_from(permitted)
      permitted.merge(hackatime_links_attributes: hackatime_links_attributes_for(names, project: @project))
    end
  end
end
