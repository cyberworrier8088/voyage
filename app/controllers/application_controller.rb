# frozen_string_literal: true

class ApplicationController < ActionController::Base
  allow_browser versions: :modern

  before_action :require_authentication!
  before_action :require_onboarding!
  before_action :set_current_actor

  helper_method :current_user, :signed_in?, :admin?, :can_review?, :settings,
                :submissions_locked?, :rail_links?, :full_bleed?, :footer?

  private

  # Whether the rail offers anywhere to go on this page. The keys that open a
  # panel are on every page regardless; this is only about the destinations,
  # and the one page that says no is the onboarding flow, whose links all point
  # at rooms you cannot use until it is finished. Controllers opt out by
  # overriding this.
  def rail_links? = true

  # Whether the page draws its own edges. Normal pages sit in a centred,
  # padded column; a full-bleed one gets the raw viewport.
  def full_bleed? = false

  # The colophon along the bottom. Dropped only by pages that own the whole
  # window, where anything after the content is a scrollbar rather than a
  # footer.
  def footer? = true

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = session[:user_id] && User.find_by(id: session[:user_id])
  end

  def signed_in? = current_user.present?

  def admin? = current_user&.admin?

  def can_review? = current_user&.can_review?

  # Names whoever is signed in for the duration of the request, so a paper
  # trail entry written from a model callback knows who to credit. Set after
  # authentication, and only ever read by the trail; nothing is authorized off
  # it.
  def set_current_actor = Current.actor = current_user

  def settings = @settings ||= Setting.current

  def submissions_locked? = settings.submissions_locked?

  def require_authentication!
    return if signed_in?

    # HEAD routes like GET but `get?` is false for it, so name both.
    session[:return_to] = request.fullpath if request.get? || request.head?
    redirect_to root_path, alert: "Sign in to continue."
  end

  # Nobody gets the run of the app with half a character sheet. One gate rather
  # than a check in each controller, so a page added later is covered by
  # default and has to opt out on purpose.
  #
  # Controllers opt out by overriding `onboarding_exempt?`. Three do: the
  # onboarding flow itself (or this loops), sessions (you must be able to sign
  # out of a flow you are stuck in), and submissions during the last step, which
  # *is* the last step.
  def require_onboarding!
    return unless signed_in?
    return if current_user.onboarded? || onboarding_exempt?

    redirect_to onboarding_path(current_user.onboarding_step)
  end

  def onboarding_exempt? = false

  # Every admin action funnels through here. Non-admins get 404, not 403, because the
  # existence of a record is itself information they have no claim to.
  def require_admin!
    return if admin?

    raise ActionController::RoutingError, "Not Found"
  end

  # Same reasoning as `require_admin!`: someone who cannot review has no way to
  # learn that a given submission exists, so this is a 404 rather than a 403.
  def require_reviewer!
    return if can_review?

    raise ActionController::RoutingError, "Not Found"
  end

  def sign_in(user)
    reset_session # rotate the session id across a privilege change
    session[:user_id] = user.id
    @current_user = user
  end
end
