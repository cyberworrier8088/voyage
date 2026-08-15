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
# at, and a redirect to the front gate would break every one of them.
class ProfilesController < ApplicationController
  skip_before_action :require_authentication!
  skip_before_action :require_onboarding!

  def show
    name = Usernames.normalize(params[:username])
    user = User.find_by(username: name)

    return render_profile(user) if user&.profile_visible?

    # A name somebody has already shared. Redirected permanently rather than
    # rewritten, so a cached unfurl and a bookmark both learn the new address.
    former = FormerUsername.find_by(username: name)
    return redirect_to(profile_path(former.user.username), status: :moved_permanently) if
      former&.user&.profile_visible?

    # Identical to a name nobody ever had. An opted-out profile that 403s tells
    # a stranger the account exists, which turns this route into a way to ask
    # "is this person in the program".
    raise ActionController::RoutingError, "Not Found"
  end

  private

  def render_profile(user)
    @user = user
    @scores = user.ability_scores
    @ceiling = Onboarding.ability_ceiling(@scores)
    @pinned = user.badges.pinned
    # Approved work only. A queue is a private thing: what somebody has handed
    # in and is waiting on is theirs to share, and a public list of pending
    # submissions is a public list of things that might be rejected.
    @projects = user.projects.approved.newest_first
  end

  # Nothing to sign in for, and no character to be missing.
  def rail_links? = false
end
