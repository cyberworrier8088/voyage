# frozen_string_literal: true

module Ui
  # The announcements feed in a <dialog>: newest first, with Older/Newer to step through the rest.
  # `open: true` shows it on connect and marks everything read for the signed-in person.
  class AnnouncementsComponent < BaseComponent
    def initialize(announcements:, current_user:, open: false)
      @announcements = announcements
      @current_user = current_user
      @open = open
    end

    def render? = @announcements.any?

    private

    attr_reader :announcements, :current_user

    def open? = @open && current_user.present?

    def read_url = current_user ? helpers.announcements_read_path : ""

    def item_classes(announcement)
      class_names("announcement doc-body", ("announcement--draft" if announcement.draft?))
    end

    def date_for(announcement) = (announcement.published_at || announcement.updated_at).to_date
  end
end
