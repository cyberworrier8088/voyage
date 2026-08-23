# frozen_string_literal: true

# The one page a stranger can read.
#
# Everything on it is the in-world character and the work. Never the email, the
# real name, a location or anything else Hack Club Auth told us: these are
# minors, and a public page carrying an identity is a different object from one
# carrying a character.
#
# Neither signed in nor onboarded, because a redirect to the front gate would
# break every shared link. The lookup, and the rule that an opted-out page
# answers exactly like a name nobody has, are in PublicProfiles, because the
# share card route has to give the same answers.
class ProfilesController < ApplicationController
  include PublicProfiles

  # The page is public and answers 404 for a name nobody has, which is what
  # keeps it from telling a stranger who is in the programme. That only holds
  # while somebody cannot ask it three thousand times a minute with a list of
  # names, so this is the other half of that answer.
  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    user = own_profile || public_profile
    return unless user

    render_profile(user)
  end

  private

  # Your own page renders even switched off, because the switch that turns it
  # back on is on it. Anybody else still gets the same 404 as a name nobody has
  # ever had.
  def own_profile
    return unless signed_in? && current_user.username.present? && current_user.character?

    current_user if Usernames.normalize(params[:username]) == current_user.username
  end

  def redirect_to_current_name(user)
    redirect_to profile_path(user.username), status: :moved_permanently
  end

  # Long enough to answer "what moved this recently", short enough that the
  # page is not a second timeline.
  LEDGER_LIMIT = 12

  def render_profile(user)
    @user = user
    @owner = user == current_user
    # The standing and what moved it, for the owner and nobody else. It used to
    # be a page of its own at /coins, which held one card and a
    # list about the person whose page this already is. A stranger gets neither:
    # the total is on the page for everybody, the trail behind it is not.
    @ledger_entries = user.ledger_entries.readable.newest_first
                          .limit(LEDGER_LIMIT).includes(:source) if @owner
    @pinned = user.badges.pinned
    # Approved work only: a public list of pending submissions is a public list
    # of things that might be rejected.
    @projects = user.projects.approved.newest_first
                    .includes(:hackatime_links, screenshot_attachment: :blob)
    # In the URL rather than a header, so a chat client that cached the old
    # card by URL fetches the new one.
    @card_digest = ShareCard.digest_for(user)
    # Everybody's, not just the owner's: a note left on a page is written to be
    # read by whoever opens it.
    @comments = user.profile_comments.newest_first.includes(:author)
  end
end
