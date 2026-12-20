# frozen_string_literal: true

class OnboardingController < ApplicationController
  include SignupStepCounting

  skip_before_action :require_authentication!

  before_action :set_step, except: :start
  before_action :require_current_step!, only: %i[show update finish]
  before_action :require_account!, only: :finish

  helper_method :applicant, :claiming_username?

  def onboarding_exempt? = true

  def dock_links? = false

  def full_bleed? = true
  def footer? = false
  def curtain? = false

  def start
    applicant.save_avatar!(avatar_params) if avatar_params.present? && !signed_in?
    email = params[:email].to_s.strip
    if email.match?(URI::MailTo::EMAIL_REGEXP)
      applicant.start!(email)
      count_signup_step("email_entered")
      redirect_to onboarding_path(step: Onboarding::FIRST_STEP)
    elsif email.empty?
      redirect_to root_path, alert: "Add your email to start."
    else
      redirect_to root_path, flash: { rejected_email: email.first(254) }
    end
  end

  def show
    count_signup_step("sign_in_shown") if sign_in_form?
    render @step
  end

  def update
    claiming = claiming_username?
    applicant.save_avatar!(avatar_params) if claiming && avatar_params.present?
    applicant.assign(step_params)

    if applicant.save(claiming ? Onboarding::LAST_STEP : @step)
      count_signup_step(claiming ? "username_claimed" : "experience_answered")
      applicant.advance! unless claiming || @step == Onboarding::LAST_STEP
      redirect_to onboarding_path(applicant.step)
    else
      render @step, status: :unprocessable_content
    end
  end

  def accept
    applicant.accept!
    count_signup_step("quest_accepted")
    redirect_to onboarding_path(@step)
  end

  def finish
    return redirect_to onboarding_path(@step) unless applicant.accepted?

    current_user.advance_onboarding!
    Onboarding::Applicant.clear(session)
    redirect_to overview_path, notice: "Quest accepted!"
  end

  private

  def applicant = @applicant ||= Onboarding::Applicant.new(session, current_user)

  # Step taken out of the allowlist, not just checked against it: `render @step` below renders a
  # template named by this value, and Brakeman can verify a frozen-constant member isn't request-steerable.
  def set_step
    @step = Onboarding::STEPS.find { |step| step == params[:step].to_s }
    redirect_to onboarding_path(Onboarding::FIRST_STEP) if @step.nil?
  end

  def require_current_step!
    return redirect_to overview_path if signed_in? && current_user.onboarded?
    return if @step == applicant.step

    redirect_to onboarding_path(applicant.step)
  end

  # Mirrors the branch of onboarding/first_project that renders the Hack Club Auth form.
  def sign_in_form?
    @step == Onboarding::LAST_STEP && applicant.accepted? && applicant.record.username.present?
  end

  def require_account!
    return if signed_in?

    session[:return_to] = onboarding_path(@step)
    redirect_to root_path, alert: "Sign in with Hack Club Auth to continue on Voyage."
  end

  # Read before the answers are assigned, so a refused username still shows the form it came from.
  def claiming_username?
    return @claiming_username if defined?(@claiming_username)

    @claiming_username = @step == Onboarding::LAST_STEP || applicant.record.username.blank?
  end

  def avatar_params
    parts = params[:avatar]
    parts.is_a?(ActionController::Parameters) ? parts.permit(*Avatar.permitted_keys) : {}
  end

  def step_params
    return params.expect(user: [ :experience_level ]) unless claiming_username?

    asks_region = applicant.record.country.blank?
    params.expect(user: asks_region ? [ :username, :shop_region ] : [ :username ])
  end
end
