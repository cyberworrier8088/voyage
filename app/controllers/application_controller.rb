# frozen_string_literal: true

class ApplicationController < ActionController::Base
  include Throttling
  include Pagination
  include ListView
  include UtmTracking

  SUSPENDED_ALERT = "This account is suspended. If you think this is a mistake, email #{Keep::CONTACT_EMAIL}.".freeze

  allow_browser versions: :modern

  before_action :require_launch!
  before_action :require_authentication!
  include Impersonation
  before_action :require_hackatime_standing!
  before_action :require_onboarding!
  before_action :set_current_actor
  after_action :record_visit
  rescue_from ActionController::InvalidAuthenticityToken, with: :stale_form

  helper_method :current_user, :signed_in?, :admin?, :can_review?, :settings,
                :submissions_locked?, :rsvp_stage?, :dock_links?, :full_bleed?, :curtain?, :promo?, :promo_in_band?,
                :landing?, :fairgrounds?, :silver_shells?, :guide_slugs

  # For pages a signed-out visitor can read: generous, so a shared address isn't refused, but a scraper is.
  def self.throttle_reads(**options)
    throttle to: 300, within: 1.minute, name: "reads", by: -> { current_user&.id || request.remote_ip },
             with: -> { head :too_many_requests }, **options
  end

  private

  def fairgrounds? = Flipper.enabled?(:fairgrounds, current_user)

  def silver_shells? = fairgrounds? && Flipper.enabled?(:silver_shells, current_user)

  def landing? = false

  # Ends the home walk from any page that completes it, so the walk doesn't restart on the next visit.
  def finish_walkthrough!
    first = current_user.tour_seen_at.nil?
    current_user.update!(tour_seen_at: Time.current) if first
    # Onboarding completes here, not on the form's last step: seeing the walkthrough is what counts.
    LedgerEntry.grant!(user: current_user, kind: :onboarding_completed) if current_user.can_earn?
    cookies[:first_unlock] = { value: current_user.id.to_s, expires: 1.day.from_now, httponly: true } if first
  end

  def dock_links? = true

  def full_bleed? = false

  def promo? = !signed_in? && dock_links?

  def promo_in_band? = promo?

  def curtain? = true

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = session[:user_id] && User.from_session(session)
  end

  def signed_in? = current_user.present?

  def admin? = current_user&.admin?

  def can_review? = current_user&.can_review?

  # So a trail entry written from a model callback knows who to credit; nothing is authorized off it.
  def set_current_actor = Current.actor = current_user

  # The session key keeps this to one insert per user per day.
  def record_visit
    return unless signed_in? && request.get?
    return if impersonating?

    today = current_user.today.iso8601
    return if session[:visit_day] == today

    VisitDay.record!(current_user)
    session[:visit_day] = today
  end

  def settings = @settings ||= Setting.current

  def guide_slugs
    @guide_slugs ||= Doc.visible_to(current_user).published.reorder(nil).pluck(:slug).to_set
  end

  def submissions_locked? = settings.submissions_locked?

  def rsvp_stage? = settings.rsvp_stage?

  # Before launch only the RSVP page and sign-in answer; admins keep the whole site, also while viewing as a member.
  def require_launch!
    return unless rsvp_stage?
    return if admin? || impersonating? || prelaunch_page?

    redirect_to root_path
  end

  def prelaunch_page? = false

  def search_term(query) = "%#{ActiveRecord::Base.sanitize_sql_like(query.to_s.strip)}%"

  # A Turbo form post gets the message as a toast and stays on the page, so the typed text is kept.
  def reject_form(message, fallback, status: :unprocessable_content)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.append_all("body", Ui::FlashComponent.new({ alert: message })), status: status
      end
      format.html { redirect_to fallback, alert: message }
      format.any { head status }
    end
  end

  def throttled_form
    reject_form("You're doing that too fast. Wait a minute, then try again.",
                url_from(request.referer) || root_path, status: :too_many_requests)
  end

  def stale_form
    return head :unprocessable_entity if request.format.json?
    return redirect_to root_path, alert: "Sign in to continue." unless signed_in?

    redirect_back fallback_location: root_path, alert: "That page was out of date, so nothing was saved. Try again."
  end

  def require_authentication!
    if signed_in? && current_user.suspended?
      reset_session
      return redirect_to root_path, alert: SUSPENDED_ALERT
    end
    return if signed_in?

    if (request.get? || request.head?) && request.format.html? && !request.xhr? && request.headers["Turbo-Frame"].blank?
      session[:return_to] = request.fullpath
    end
    redirect_to root_path, alert: "Sign in to continue."
  end

  # Runs even where require_authentication! is skipped, so public pages close to a banned account too.
  def require_hackatime_standing!
    return unless signed_in?

    queue_hackatime_trust_check if current_user.hackatime_trust_stale?
    return unless current_user.hackatime_restricted?
    return if hackatime_restriction_exempt?

    redirect_to hackatime_restriction_path, status: :see_other
  end

  # Stamped before the job runs so concurrent requests don't each queue one.
  def queue_hackatime_trust_check
    current_user.update_column(:hackatime_trust_checked_at, Time.current)
    HackatimeTrustCheckJob.perform_later(current_user.id)
  end

  def hackatime_restriction_exempt? = false

  def require_onboarding!
    return unless signed_in?
    return if current_user.onboarded? || onboarding_exempt?

    redirect_to onboarding_path(current_user.onboarding_step)
  end

  def onboarding_exempt? = false

  # 404 and not 403: the existence of a record is information a non-admin has no claim to.
  def require_admin!
    return if admin?

    raise ActionController::RoutingError, "Not Found"
  end

  def require_reviewer!
    return if can_review?

    raise ActionController::RoutingError, "Not Found"
  end

  def sign_in(user)
    reset_session # rotate the session id across a privilege change
    session[:user_id] = user.id
    user.stamp_session(session)
    @current_user = user
  end
end
