# frozen_string_literal: true

# Public profile page — accessible with no auth or onboarding, since a
# redirect would break shared links. Never shows PII from Hack Club Auth
# (email, real name, location) — only the in-world character and work,
# since these are minors. Lookup and the opted-out-behaves-like-404 rule
# live in PublicProfiles since the share card route needs the same answers.
class ProfilesController < ApplicationController
  include PublicProfiles

  # 404-for-unknown-name only hides who's in the programme if it can't be
  # brute-forced; this throttle is the other half of that guarantee.
  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    user = own_profile || public_profile
    return unless user

    render_profile(user)
  end

  private

  # Your own page always renders, even opted-out, since the opt-back-in
  # control lives on it. Anyone else gets the same 404 as an unknown name.
  def own_profile
    return unless signed_in? && current_user.username.present? && current_user.character?

    current_user if Usernames.normalize(params[:username]) == current_user.username
  end

  def redirect_to_current_name(user)
    redirect_to profile_path(user.username), status: :moved_permanently
  end

  LEDGER_LIMIT = 12

  def render_profile(user)
    @user = user
    @owner = user == current_user
    # Ledger trail (formerly its own /coins page) is owner-only; the total
    # itself is shown to everyone.
    @ledger_entries = user.ledger_entries.readable.newest_first
                          .limit(LEDGER_LIMIT).includes(:source) if @owner
    @pinned = user.badges.pinned
    # Public list must exclude pending submissions — they might get rejected.
    @projects = user.projects.approved.newest_first
                    .includes(:hackatime_links, screenshot_attachment: :blob)
    # Digest in the URL, not a header, so a client that cached the card by
    # URL fetches the updated one.
    @card_digest = ShareCard.digest_for(user)
    @comments = user.profile_comments.newest_first.includes(:author)
  end
end
