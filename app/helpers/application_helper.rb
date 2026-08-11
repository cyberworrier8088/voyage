# frozen_string_literal: true

module ApplicationHelper
  def main_nav_links
    return [] unless signed_in?

    links = [
      Ui::NavComponent::Link.new(label: "Submissions", href: projects_path,
                                 active: controller_name == "projects" && !admin_area?)
    ]
    if admin?
      links << Ui::NavComponent::Link.new(label: "Court", href: admin_root_path, active: false)
    end
    links
  end

  def admin_nav_links
    [
      Ui::NavComponent::Link.new(label: "Overview", href: admin_root_path,
                                 active: controller_name == "dashboard"),
      Ui::NavComponent::Link.new(label: "Users", href: admin_users_path,
                                 active: controller_name == "users"),
      Ui::NavComponent::Link.new(label: "Submissions", href: admin_projects_path,
                                 active: controller_name == "projects" && admin_area?)
    ]
  end

  def admin_area? = controller_path.start_with?("admin/")

  # From thirdrail: render a block only for admins. Handy for slipping a
  # moderator-only control into a participant-facing view.
  def admin_tool(**options, &block)
    return unless current_user&.admin?

    tag.div(class: token_list("admin-tool", options.delete(:class)), **options, &block)
  end

  def hours(seconds) = "#{(seconds.to_i / 3600.0).round(1)}h"

  def short_date(date) = date.present? ? date.to_date.strftime("%-d %b %Y") : "—"
end
