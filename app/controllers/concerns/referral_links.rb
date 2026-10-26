# frozen_string_literal: true

module ReferralLinks
  SESSION_KEY = :referrer_id

  private

  def remember_referrer(user)
    session[SESSION_KEY] = user.id if user && !signed_in?
  end

  def referrer_from_param
    name = params[:ref]
    return unless name.is_a?(String) && name.present? && !signed_in?

    User.publicly_visible.find_by(username: Usernames.normalize(name))
  end
end
