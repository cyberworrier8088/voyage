# frozen_string_literal: true

class ProjectLinksComponent < Ui::BaseComponent
  LINKS = [
    [ :repo_url, "Repository", :code_bracket ],
    [ :demo_url, "Demo", :arrow_top_right_on_square ]
  ].freeze

  def initialize(project:)
    @project = project
  end

  def render? = links.any?

  private

  def links
    @links ||= LINKS.filter_map do |attribute, label, icon|
      url = @project.public_send(attribute)
      [ url, label, icon ] if url.present? && HttpUrl::FORMAT.match?(url)
    end
  end
end
