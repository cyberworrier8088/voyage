# frozen_string_literal: true

class ApplicationController < ActionController::Base
  allow_browser versions: :modern

  before_action :require_authentication!

  helper_method :current_user, :signed_in?, :admin?, :settings, :submissions_locked?,
                :sidebar?, :full_bleed?

  private

  # Every page hangs off the signpost except the front gate, which is a
  # standalone landing page. Controllers opt out by overriding this.
  def sidebar? = true

  # Whether the page draws its own edges. Normal pages sit in a centred,
  # padded column; a full-bleed one gets the raw viewport.
  def full_bleed? = false

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = session[:user_id] && User.find_by(id: session[:user_id])
  end

  def signed_in? = current_user.present?

  def admin? = current_user&.admin?

  def settings = @settings ||= Setting.current

  def submissions_locked? = settings.submissions_locked?

  def require_authentication!
    return if signed_in?

    # HEAD routes like GET but `get?` is false for it, so name both.
    session[:return_to] = request.fullpath if request.get? || request.head?
    redirect_to root_path, alert: "Sign in to continue."
  end

  # Every admin action funnels through here. Non-admins get 404, not 403 — the
  # existence of a record is itself information they have no claim to.
  def require_admin!
    return if admin?

    raise ActionController::RoutingError, "Not Found"
  end

  def sign_in(user)
    reset_session # rotate the session id across a privilege change
    session[:user_id] = user.id
    @current_user = user
  end
end
