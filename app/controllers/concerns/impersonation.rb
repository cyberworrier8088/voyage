# frozen_string_literal: true

# An admin views the site as another user. Read-only: any non-GET request is refused, so an admin
# can never spend, post or submit as someone else.
module Impersonation
  extend ActiveSupport::Concern

  IMPERSONATOR_KEY = :impersonator_id
  STARTED_AT_KEY = :impersonation_started_at
  MAX_DURATION = 1.hour

  included do
    prepend_before_action :expire_impersonation
    before_action :refuse_writes_while_impersonating
    helper_method :impersonating?, :impersonator
  end

  private

  def impersonating? = session[IMPERSONATOR_KEY].present?

  def impersonator
    return @impersonator if defined?(@impersonator)

    @impersonator = impersonating? ? User.find_by(id: session[IMPERSONATOR_KEY]) : nil
  end

  def start_impersonating(user)
    admin = current_user
    started_at = Time.current
    reset_session
    session[:user_id] = user.id
    user.stamp_session(session)
    session[IMPERSONATOR_KEY] = admin.id
    session[STARTED_AT_KEY] = started_at.to_i
    @current_user = user
    @impersonator = admin
  end

  # Returns the admin, or nil when the admin account has since lost its role or been removed.
  def stop_impersonating
    admin = impersonator
    reset_session
    remove_instance_variable(:@current_user) if defined?(@current_user)
    remove_instance_variable(:@impersonator) if defined?(@impersonator)
    return nil unless admin&.admin? && !admin.suspended?

    sign_in(admin)
    admin
  end

  def expire_impersonation
    return unless impersonating?

    started_at = session[STARTED_AT_KEY].to_i
    still_valid = impersonator&.admin? && !impersonator.suspended? && Time.zone.at(started_at) > MAX_DURATION.ago
    return if still_valid

    target = current_user
    admin = stop_impersonating
    AdminAction.record(actor: admin, target: target, action: "user.impersonation_expired") if admin && target
    redirect_to(admin ? admin_root_path : root_path, alert: "Viewing as another user timed out.")
  end

  def refuse_writes_while_impersonating
    return unless impersonating?
    # OAuth connect callbacks are GETs that write the signed-in user's account.
    return if (request.get? || request.head?) && !request.path.start_with?("/auth/")
    return if impersonation_write_allowed?

    message = "You're viewing as #{current_user&.display_name}. Nothing can be changed in this mode."
    respond_to do |format|
      format.html { redirect_back fallback_location: root_path, alert: message }
      format.any { head :forbidden }
    end
  end

  def impersonation_write_allowed? = false
end
