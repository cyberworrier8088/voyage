# frozen_string_literal: true

# Must 404 identically for an opted-out profile: a 403 vs 404 mismatch would leak whether the name exists.
module PublicProfiles
  extend ActiveSupport::Concern

  included do
    skip_before_action :require_authentication!
    skip_before_action :require_onboarding!
  end

  private

  def own_profile
    return unless signed_in? && current_user.username.present?

    current_user if Usernames.normalize(params[:username]) == current_user.username
  end

  def public_profile
    name = Usernames.normalize(params[:username])
    user = User.find_by(username: name)

    return user if user&.profile_visible?
    # Admins still reach a hidden profile, where the view shows them the suspension banner.
    return user if admin? && user&.hidden_from_public? && user.username.present?

    former = FormerUsername.find_by(username: name) unless user
    if former&.user&.profile_visible?
      redirect_to_current_name(former.user)
      return nil
    end

    raise ActionController::RoutingError, "Not Found"
  end

  def redirect_to_current_name(_user) = raise(NotImplementedError)

  def profile_sidebar(user)
    @user = user
    @owner = user == current_user
    @pinned = user.badges.pinned
    @card_digest = ShareCard.digest_for(user)
  end

  def profile_projects(user) = user.projects.kept.real.newest_first
                                   .includes(:hackatime_links, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)

  def dock_links? = signed_in? && current_user.onboarded?
end
