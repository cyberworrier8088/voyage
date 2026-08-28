# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Throttling
  include Pagination

  allow_browser versions: :modern

  before_action :require_authentication!
  before_action :require_onboarding!
  before_action :set_current_actor

  helper_method :current_user, :signed_in?, :admin?, :can_review?, :settings,
                :submissions_locked?, :sidebar_links?, :full_bleed?, :footer?, :curtain?

  private

  # Only about the sidebar's destinations: the links that open a panel are on every
  # page regardless. Controllers opt out by overriding this.
  def sidebar_links? = true

  # A full-bleed page gets the raw viewport instead of the padded column.
  def full_bleed? = false

  # Dropped only by pages that own the whole window, where anything after the
  # content is a scrollbar rather than a footer.
  def footer? = true

  # The wipe/loading screen between page visits. Dropped by pages that are
  # themselves one continuous scene, where a curtain between steps would
  # break the illusion of it being a single place rather than a stack of pages.
  def curtain? = true

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = session[:user_id] && User.find_by(id: session[:user_id])
  end

  def signed_in? = current_user.present?

  def admin? = current_user&.admin?

  def can_review? = current_user&.can_review?

  # So a trail entry written from a model callback knows who to credit. Read
  # only by the trail; nothing is authorized off it.
  def set_current_actor = Current.actor = current_user

  def settings = @settings ||= Setting.current

  def submissions_locked? = settings.submissions_locked?

  # ILIKE rather than LIKE: someone searching for "ada" expects to find
  # "Ada", and PostgreSQL's LIKE is case-sensitive.
  def search_term(query) = "%#{ActiveRecord::Base.sanitize_sql_like(query.to_s.strip)}%"

  def require_authentication!
    return if signed_in?

    # HEAD routes like GET but `get?` is false for it, so name both.
    session[:return_to] = request.fullpath if request.get? || request.head?
    redirect_to root_path, alert: "Sign in to continue."
  end

  # One gate rather than a check in each controller, so a page added later is
  # covered by default and has to opt out with `onboarding_exempt?`. Three do:
  # the onboarding flow (or this loops), sessions (you must be able to sign out
  # of a flow you are stuck in), and the Hackatime handshake.
  def require_onboarding!
    return unless signed_in?
    return if current_user.onboarded? || onboarding_exempt?

    redirect_to onboarding_path(current_user.onboarding_step)
  end

  def onboarding_exempt? = false

  # 404 and not 403: the existence of a record is itself information a
  # non-admin has no claim to.
  def require_admin!
    return if admin?

    raise ActionController::RoutingError, "Not Found"
  end

  # 404 for the same reason as `require_admin!`.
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
