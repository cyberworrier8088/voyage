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

  # Everything a button that kicks off an OmniAuth request phase needs. There
  # are three of them (Hack Club sign-in, and Hackatime in two places) and all
  # three need the same two unobvious things, so the reasons live here once
  # rather than in each view:
  #
  #   `method: :post`, because OmniAuth is configured POST-only — see
  #   config/initializers/omniauth.rb — so these cannot be plain links.
  #
  #   `turbo: false`, because the request phase answers with a 302 to the
  #   provider's own origin. Turbo submits forms over fetch, and fetch cannot
  #   hand a cross-origin redirect back to the page, so Turbo swallows the
  #   response and the button appears to do nothing whatsoever. Switching Turbo
  #   off puts the submission back on the browser, which follows it fine. This
  #   is not optional decoration: without it, sign-in is simply broken.
  def provider_button_options(provider)
    { href: auth_request_path(provider: provider), method: :post,
      form: { data: { turbo: false } } }
  end

  def hours(seconds) = "#{(seconds.to_i / 3600.0).round(1)}h"

  def short_date(date) = date.present? ? date.to_date.strftime("%-d %b %Y") : "—"
end
