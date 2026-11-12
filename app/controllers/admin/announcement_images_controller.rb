# frozen_string_literal: true

module Admin
  class AnnouncementImagesController < BaseController
    def destroy
      announcement = Announcement.find(params[:announcement_id])
      image = announcement.images.find(params[:id])
      image.purge_later
      AdminAction.record(actor: current_user, target: announcement, action: "announcement.image_removed",
                         changes: { "filename" => image.filename.to_s })
      redirect_to edit_admin_announcement_path(announcement), status: :see_other, notice: "Image removed."
    end
  end
end
