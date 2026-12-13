# frozen_string_literal: true

# A reship can add to the tutorial links and other programmes an earlier ship listed, never drop them.
# The saved values are read, not the assigned ones, so a failed ship doesn't lock what was just typed.
module ProjectsHelper
  def earlier_tutorial_links(project)
    project.shipped_before? ? project.attribute_in_database(:tutorial_links) : []
  end

  def earlier_elsewhere_programs(project)
    return unless project.shipped_before? && project.attribute_in_database(:submitted_elsewhere)

    project.attribute_in_database(:elsewhere_programs).to_s
  end
end
