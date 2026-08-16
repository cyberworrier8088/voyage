# frozen_string_literal: true

# Finding the account behind a `/u/:username` request, for the page and its
# share card.
#
# Shared rather than written twice because it enforces a privacy rule: an
# opted-out profile has to be indistinguishable from a name nobody has ever
# had, on every route. A card that 403s where the page 404s answers "is this
# person in the program" for anybody willing to guess a name.
module PublicProfiles
  extend ActiveSupport::Concern

  included do
    skip_before_action :require_authentication!
    skip_before_action :require_onboarding!
  end

  private

  # Nil once a redirect has been issued, and ActionController::RoutingError,
  # which the app turns into an ordinary 404, for everything else.
  def public_profile
    name = Usernames.normalize(params[:username])
    user = User.find_by(username: name)

    return user if user&.profile_visible?

    # Redirected permanently rather than rewritten, so a cached unfurl and a
    # bookmark both learn the new address.
    former = FormerUsername.find_by(username: name)
    if former&.user&.profile_visible?
      redirect_to_current_name(former.user)
      return nil
    end

    raise ActionController::RoutingError, "Not Found"
  end

  def redirect_to_current_name(_user) = raise(NotImplementedError)

  # Somebody signed in who follows a link here is still inside the app and
  # keeps the sidebar. Gated on `onboarded?` rather than the session alone,
  # because half the destinations are locked against progress an account
  # part-way through onboarding has not got.
  def sidebar_links? = signed_in? && current_user.onboarded?
end
