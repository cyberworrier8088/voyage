# frozen_string_literal: true

# Resolves the account behind a /u/:username request, for both the page and
# its share card. Both must 404 identically for an opted-out profile — a
# 403 vs 404 mismatch would leak whether the name exists at all.
module PublicProfiles
  extend ActiveSupport::Concern

  included do
    skip_before_action :require_authentication!
    skip_before_action :require_onboarding!
  end

  private

  # Returns nil after issuing a redirect; raises RoutingError (→ 404) otherwise.
  def public_profile
    name = Usernames.normalize(params[:username])
    user = User.find_by(username: name)

    return user if user&.profile_visible?

    # Permanent redirect (not a rewrite) so cached unfurls/bookmarks pick up the new name.
    former = FormerUsername.find_by(username: name)
    if former&.user&.profile_visible?
      redirect_to_current_name(former.user)
      return nil
    end

    raise ActionController::RoutingError, "Not Found"
  end

  def redirect_to_current_name(_user) = raise(NotImplementedError)

  # Gated on onboarded?, not just signed_in?, since sidebar destinations
  # assume onboarding progress a partial account doesn't have.
  def sidebar_links? = signed_in? && current_user.onboarded?
end
