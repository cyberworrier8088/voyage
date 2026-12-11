# frozen_string_literal: true

class ProjectCardComponent < Ui::BaseComponent
  # `cover` is an image_tag source used when the project has no screenshot. With `placeholder: false`,
  # a project with neither gets no art.
  def initialize(project:, href: nil, show_owner: false, show_status: true, sunken: false, cover: nil,
                 placeholder: true, show_hours_when_zero: true, card_class: nil)
    @project = project
    @href = href
    @show_owner = show_owner
    @show_status = show_status
    @sunken = sunken
    @cover = cover
    @placeholder = placeholder
    @show_hours_when_zero = show_hours_when_zero
    @card_class = card_class
  end

  private

  attr_reader :project, :href, :show_owner, :show_status, :sunken, :cover, :placeholder, :show_hours_when_zero,
              :card_class

  def link_count = project.hackatime_links.size

  def hours = project.counted_hours

  def cover? = cover.present? && !project.screenshot_viewable?

  def art? = project.screenshot_viewable? || cover? || placeholder

  def hours? = show_hours_when_zero || hours >= 0.1

  def strip? = hours? || show_status || project.deleted? || link_count.positive?
end
