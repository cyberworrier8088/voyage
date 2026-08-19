# frozen_string_literal: true

# Where an admin goes to check the time behind a submission.
#
# Both links point at other people's tools, so they are built here rather than
# typed into a view: when one of those tools changes its paths, this is the
# file that changes.
module FraudHelper
  # The time tracking for one participant, already narrowed to the projects
  # this submission counts. Nil without a Hackatime id, because the whole page
  # is addressed by it.
  #
  # `from` and `to` narrow it to the days a ship covers, so the heartbeats on
  # screen are the ones the hours were taken from. Telescreen reads that range
  # as one `d` parameter of two ISO dates joined by a hyphen.
  def telescreen_url(project, from: nil, to: nil)
    id = project.user.hackatime_user_id.presence
    return nil if id.blank?

    names = project.hackatime_links.map(&:hackatime_project_name)
    query = { u: id, p: names.join(","), d: telescreen_range(from, to) }.compact_blank

    "#{Rails.application.config.fraud.telescreen_url}/workbench/hackatime/overview?#{query.to_query}"
  end

  # Both ends or neither: a half-open range would silently show everything
  # from one side of it. Whole days, since Telescreen filters by date.
  def telescreen_range(from, to)
    return nil if from.blank? || to.blank?

    first, last = [ from.to_date, to.to_date ].minmax
    "#{first.iso8601}-#{last.iso8601}"
  end

  # The submission's own page on Joe. Nil until Joe has taken it, which is also
  # the honest answer while the integration is switched off.
  #
  # JOE.md documents the API and not the dashboard, so the path here is the
  # obvious one and not a documented one. If it is wrong, it is wrong in one
  # place.
  def joe_project_url(project)
    return nil if project.fraud_project_id.blank?

    "#{Rails.application.config.fraud.base_url}/projects/#{project.fraud_project_id}"
  end
end
