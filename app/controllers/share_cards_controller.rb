# frozen_string_literal: true

# The PNG behind `og:image` on a public profile, and the file the "Save the
# card" button downloads.
#
# Served from our own route rather than from an Active Storage URL. A blob URL
# is a redirect to a signed, expiring address, and a link posted to a chat
# server months ago has to still resolve to a picture; this one is a plain
# 200 at an address that never changes.
class ShareCardsController < ApplicationController
  include PublicProfiles

  # Same enumeration guard as the profile page, and this one draws an image, so
  # the limit is also what stops a stranger spending the app's CPU on it.
  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  # How long a client may keep the bytes without asking again. Short, because
  # the address is stable while the card behind it is not: the ETag is what
  # actually saves the transfer, and it is exact.
  CACHE_FOR = 5.minutes

  def show
    return unless (user = public_profile)

    card = user.share_card!

    # An exact ETag, so a client that already has this card gets a 304 and no
    # pixels. `public` because there is nothing private in it and every chat
    # client that draws one is a shared cache.
    expires_in CACHE_FOR, public: true
    fresh_when(etag: user.share_card_digest, last_modified: card.created_at, public: true)
    return if performed?

    send_data card.download, type: "image/png", disposition: disposition,
              filename: "#{user.username}-#{Keep::NAME.parameterize}.png"
  rescue ShareCard::Error => e
    # A missing ImageMagick should cost the page its picture, not its 200. The
    # program's own card is the wrong size for the tags the page declares, and
    # every unfurler scales rather than refuses.
    Rails.logger.error("[share card] #{e.message}")
    redirect_to Keep.hero_url, allow_other_host: false
  end

  private

  def disposition = params[:download].present? ? "attachment" : "inline"

  def redirect_to_current_name(user)
    redirect_to profile_card_path(user.username), status: :moved_permanently
  end
end
