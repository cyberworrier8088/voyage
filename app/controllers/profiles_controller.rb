# frozen_string_literal: true

# The one page in this app a stranger can read.
#
# Everything on it is the in-world character and the work: the character name,
# the kin and calling, the four abilities, standing, the run, the badges on
# display and the submissions that got through. Never the email, the real name,
# a location or anything else Hack Club Auth told us. These are minors, and a
# public page carrying an identity is a different object from one carrying a
# character.
#
# Not signed in, and not onboarded either: this is the page shared links point
# at, and a redirect to the front gate would break every one of them. The
# lookup, and the rule that an opted-out page answers exactly like a name
# nobody has, are in PublicProfiles because the share card route has to give
# the same answers.
class ProfilesController < ApplicationController
  include PublicProfiles

  def show
    return unless (user = public_profile)

    render_profile(user)
  end

  private

  def redirect_to_current_name(user)
    redirect_to profile_path(user.username), status: :moved_permanently
  end

  def render_profile(user)
    @user = user
    @scores = user.ability_scores
    @ceiling = Onboarding.ability_ceiling(@scores)
    @pinned = user.badges.pinned
    # Approved work only. A queue is a private thing: what somebody has handed
    # in and is waiting on is theirs to share, and a public list of pending
    # submissions is a public list of things that might be rejected.
    @projects = user.projects.approved.newest_first
    # In the URL rather than in a header, so a chat client that has already
    # cached the old card by URL fetches the new one instead of showing art
    # from before the last coin.
    @card_digest = ShareCard.digest_for(user)
  end
end
