# frozen_string_literal: true

# A reship can add to the tutorial links and other programmes an earlier ship listed, never drop them.
module ProjectsHelper
  def earlier_tutorial_links(project)
    project.shipped_before? ? project.tutorial_links : []
  end

  def earlier_elsewhere_programs(project)
    project.elsewhere_programs.to_s if project.shipped_before? && project.submitted_elsewhere
  end

  # The locked text counts toward the length limit, and the member can't shorten it.
  def elsewhere_programs_room(programs)
    limit = Project.validators_on(:elsewhere_programs).grep(ActiveModel::Validations::LengthValidator)
                   .filter_map { it.options[:maximum] }.min
    [ limit - programs.length - ", ".length, 0 ].max
  end
end
