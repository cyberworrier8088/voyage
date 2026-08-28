# frozen_string_literal: true

# Shared by the participant's and admin's grids; `href` decides where it links.
class ProjectCardComponent < Ui::BaseComponent
  def initialize(project:, href: nil, show_owner: false)
    @project = project
    @href = href
    @show_owner = show_owner
  end

  private

  attr_reader :project, :href, :show_owner

  def link_count = project.hackatime_links.size

  def hours = project.counted_hours

  def screenshot_ready? = project.screenshot_viewable?
end
