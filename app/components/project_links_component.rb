# frozen_string_literal: true

class ProjectLinksComponent < Ui::BaseComponent
  LINKS = [
    [ :repo_url, "Repository", "Code", :code_bracket ],
    [ :demo_url, "Demo", "Demo", :arrow_top_right_on_square ]
  ].freeze

  def initialize(project:, labelled: false, short: false)
    @project = project
    @labelled = labelled
    @short = short
  end

  def render? = links.any?

  private

  attr_reader :labelled

  def links
    @links ||= LINKS.filter_map do |attribute, label, short_label, icon|
      url = @project.public_send(attribute)
      [ url, @short ? short_label : label, icon ] if url.present? && HttpUrl::FORMAT.match?(url)
    end
  end
end
