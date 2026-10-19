# frozen_string_literal: true

module Admin
  class AnnouncementImagesController < BaseController
    def destroy
      announcement = Announcement.find(params[:announcement_id])
      announcement.images.find(params[:id]).purge_later
      redirect_to edit_admin_announcement_path(announcement), status: :see_other, notice: "Image removed."
    end
  end
end
