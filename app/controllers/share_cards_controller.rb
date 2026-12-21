# frozen_string_literal: true

# Served from our own route, not an Active Storage blob URL, which expires and would break old links.
class ShareCardsController < ApplicationController
  include PublicProfiles

  # Same enumeration-guard throttle as the profile page; also caps the CPU cost of image generation.
  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  CACHE_FOR = 5.minutes

  def show
    return unless (user = public_profile)

    card = user.share_card!

    # Only admins reach a hidden member's card, and a shared cache must not keep it.
    if user.profile_visible?
      expires_in CACHE_FOR, public: true
      fresh_when(etag: user.share_card_digest, last_modified: card.created_at, public: true)
      return if performed?
    else
      response.headers["Cache-Control"] = "private, no-store"
    end

    send_data user.share_card_png(card), type: "image/png", disposition: disposition,
              filename: "#{user.username}-#{Keep::NAME.parameterize}.png"
  rescue ShareCard::Error => e
    Rails.logger.error("[share card] #{e.message}")
    redirect_to Keep::OG_IMAGE_URL, allow_other_host: false
  end

  private

  def disposition = params[:download].present? ? "attachment" : "inline"

  def redirect_to_current_name(user)
    redirect_to profile_card_path(user.username), status: :moved_permanently
  end
end
