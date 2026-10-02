# frozen_string_literal: true

class ProjectCardComponent < Ui::BaseComponent
  def initialize(project:, href: nil, show_owner: false, show_status: true)
    @project = project
    @href = href
    @show_owner = show_owner
    @show_status = show_status
  end

  private

  attr_reader :project, :href, :show_owner, :show_status

  def link_count = project.hackatime_links.size

  def hours = project.counted_hours
end
