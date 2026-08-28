# frozen_string_literal: true

# The PNG behind `og:image` and the "Save the card" download.
#
# Served from our own route rather than an Active Storage blob URL (which
# redirects to a signed, expiring address) so a link posted to chat months
# ago keeps resolving to a plain 200 at a stable address.
class ShareCardsController < ApplicationController
  include PublicProfiles

  # Same enumeration-guard throttle as the profile page; also caps the CPU
  # cost of image generation.
  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  # Kept short since the address is stable but the card isn't — the exact
  # ETag below is what actually saves the transfer.
  CACHE_FOR = 5.minutes

  def show
    return unless (user = public_profile)

    card = user.share_card!

    # `public:` since this is a shared cache (chat clients unfurling the link).
    expires_in CACHE_FOR, public: true
    fresh_when(etag: user.share_card_digest, last_modified: card.created_at, public: true)
    return if performed?

    send_data card.download, type: "image/png", disposition: disposition,
              filename: "#{user.username}-#{Keep::NAME.parameterize}.png"
  rescue ShareCard::Error => e
    # Falls back to the hero image rather than erroring the whole page.
    Rails.logger.error("[share card] #{e.message}")
    redirect_to Keep.hero_url, allow_other_host: false
  end

  private

  def disposition = params[:download].present? ? "attachment" : "inline"

  def redirect_to_current_name(user)
    redirect_to profile_card_path(user.username), status: :moved_permanently
  end
end
