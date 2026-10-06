# frozen_string_literal: true

class OnboardingSkipsController < ApplicationController
  skip_before_action :require_authentication!

  before_action :require_unfinished!

  helper_method :applicant

  def onboarding_exempt? = true

  def sidebar_links? = false

  def full_bleed? = true
  def footer? = false
  def curtain? = false

  def show
    @signing_in = !signed_in? && applicant.skipped? && applicant.record.username.present? && params[:change].blank?
    session[:return_to] = onboarding_skip_path if @signing_in
  end

  def update
    applicant.assign(params.expect(user: [ :username ]))
    return render(:show, status: :unprocessable_content) unless applicant.save(Onboarding::LAST_STEP)

    applicant.skip!
    return redirect_to(onboarding_skip_path) unless signed_in?

    Onboarding::Applicant.clear(session)
    redirect_to new_project_path, notice: "Quest accepted!"
  end

  private

  def applicant = @applicant ||= Onboarding::Applicant.new(session, current_user)

  def require_unfinished!
    redirect_to overview_path if signed_in? && current_user.onboarded?
  end
end
