# frozen_string_literal: true

module Ui
  class PaletteComponent < BaseComponent
    def self.available_to?(user) = user.present? && (user.admin? || user.onboarded?)

    def initialize(user:)
      @user = user
    end

    def render? = self.class.available_to?(@user)

    private

    def admin? = @user.admin?

    def url = admin? ? helpers.admin_palette_path : helpers.people_search_path

    def dialog_label = admin? ? "Jump to a page" : "Search Voyage"

    def placeholder = admin? ? "Jump to a page, user, project or order…" : "Jump to a page, member, project or devlog…"

    def input_label = admin? ? "Search admin pages and records" : "Search pages, members, projects and devlogs"

    def pages = admin? ? admin_pages : member_pages

    def member_pages
      [
        [ "Map", helpers.overview_path ],
        [ "Feed", helpers.feed_path ],
        [ "Shop", helpers.shop_path ],
        [ "Projects", helpers.projects_path ],
        [ "Settings", helpers.settings_path ]
      ]
    end

    def admin_pages
      [
        [ "Admin dashboard", helpers.admin_root_path ],
        [ "Users", helpers.admin_users_path ],
        [ "Audit log", helpers.admin_audit_log_path ],
        [ "Projects", helpers.admin_projects_path ],
        [ "Campaigns", helpers.admin_campaigns_path ],
        [ "Docs", helpers.admin_docs_path ],
        [ "Announcements", helpers.admin_announcements_path ],
        [ "Shop items", helpers.admin_shop_items_path ],
        [ "Fulfilment", helpers.fulfilment_root_path ],
        [ "Review queue", helpers.review_root_path ],
        [ "Config", helpers.admin_config_path ]
      ]
    end
  end
end
