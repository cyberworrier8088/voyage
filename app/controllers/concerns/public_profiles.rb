# frozen_string_literal: true

# Finding the account behind a `/u/:username` request, for the two controllers
# that answer on one: the page and its share card.
#
# Shared rather than written twice because the rule it enforces is a privacy
# rule, and a second copy of it is a second place for the two answers to drift
# apart. An opted-out profile has to be indistinguishable from a name nobody
# has ever had, on every route that takes a username. A card that 403s where
# the page 404s is the same leak as a page that 403s: it answers "is this
# person in the program" for anybody willing to guess a name.
module PublicProfiles
  extend ActiveSupport::Concern

  included do
    skip_before_action :require_authentication!
    skip_before_action :require_onboarding!
  end

  private

  # The visible account, or nil once a redirect has been issued. Raises
  # ActionController::RoutingError, which the app turns into an ordinary 404,
  # for everything else.
  def public_profile
    name = Usernames.normalize(params[:username])
    user = User.find_by(username: name)

    return user if user&.profile_visible?

    # A name somebody has already shared. Redirected permanently rather than
    # rewritten, so a cached unfurl and a bookmark both learn the new address.
    former = FormerUsername.find_by(username: name)
    if former&.user&.profile_visible?
      redirect_to_current_name(former.user)
      return nil
    end

    raise ActionController::RoutingError, "Not Found"
  end

  # Where the old name goes. Each controller answers for its own route.
  def redirect_to_current_name(_user) = raise(NotImplementedError)

  # A public page, but not always a public visitor. Somebody signed in who
  # follows a link to a profile is still inside the app and should not lose the
  # way back to it, so they keep the rail. A stranger has nowhere to be sent:
  # every destination on it needs a session, and `rail_keys` returns none of
  # them without one anyway.
  #
  # Gated on `onboarded?` rather than on the session alone, because half the
  # destinations are sealed against progress that an account part-way through
  # the way in has not got.
  def rail_links? = signed_in? && current_user.onboarded?
end
