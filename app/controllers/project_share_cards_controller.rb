# frozen_string_literal: true

class ProjectShareCardsController < ApplicationController
  skip_before_action :require_authentication!
  skip_before_action :require_onboarding!

  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    project = Project.find_by(id: params[:id])
    # 404 either way: whether a hidden owner's project exists is not the requester's business.
    raise ActionController::RoutingError, "Not Found" unless project && (project.publicly_viewable? || project.user == current_user)

    card = project.share_card!

    if project.publicly_viewable?
      expires_in ShareCardsController::CACHE_FOR, public: true
      fresh_when(etag: project.share_card_digest, last_modified: card.created_at, public: true)
      return if performed?
    else
      response.headers["Cache-Control"] = "private, no-store"
    end

    send_data project.share_card_png(card), type: "image/png", disposition: params[:download].present? ? "attachment" : "inline",
              filename: "#{project.share_card_filename}-#{Keep::NAME.parameterize}.png"
  rescue ShareCard::Error => e
    Rails.logger.error("[share card] project #{params[:id]}: #{e.message}")
    redirect_to Keep::OG_IMAGE_URL, allow_other_host: false
  end
end
