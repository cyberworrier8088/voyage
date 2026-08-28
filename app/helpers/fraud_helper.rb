# frozen_string_literal: true

# Builds links to admin fraud-review tools (Telescreen, Joe), centralized so
# a path change in either tool only needs updating here.
module FraudHelper
  # Nil without a Hackatime id, since Telescreen addresses by it.
  # `from`/`to` narrow to the days the ship covers; Telescreen expects them
  # as one `d` param, two ISO dates joined by a hyphen.
  def telescreen_url(project, from: nil, to: nil)
    id = project.user.hackatime_user_id.presence
    return nil if id.blank?

    names = project.hackatime_links.map(&:hackatime_project_name)
    query = { u: id, p: names.join(","), d: telescreen_range(from, to) }.compact_blank

    "#{Rails.application.config.fraud.telescreen_url}/workbench/hackatime/overview?#{query.to_query}"
  end

  # Both ends or neither, since a half-open range would show everything from one side.
  def telescreen_range(from, to)
    return nil if from.blank? || to.blank?

    first, last = [ from.to_date, to.to_date ].minmax
    "#{first.iso8601}-#{last.iso8601}"
  end

  # Nil until Joe has taken the project (or while the integration is off).
  def joe_project_url(project)
    return nil if project.fraud_project_id.blank?

    fraud = Rails.application.config.fraud
    "#{fraud.base_url}/ysws/#{fraud.event_id}/projects/#{project.fraud_project_id}"
  end
end
