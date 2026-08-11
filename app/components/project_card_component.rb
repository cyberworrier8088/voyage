# frozen_string_literal: true

# One submission, as it appears in a grid. Shared by the participant's list
# and the admin's, with `href` deciding where it points — so the two views can
# never drift apart visually.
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
