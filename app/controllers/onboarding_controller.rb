# frozen_string_literal: true

# Runs signed out; Onboarding::Applicant holds a visitor's answers in the
# session until there's an account to write them to.
class OnboardingController < ApplicationController
  skip_before_action :require_authentication!

  before_action :set_step
  # Also guards `update`: a stale tab re-posting an earlier step must not
  # call advance! again and walk the account past steps it never saw.
  before_action :require_current_step!, only: %i[show update finish]
  before_action :require_account!, only: :finish

  helper_method :applicant

  def onboarding_exempt? = true

  def sidebar_links? = false

  def full_bleed? = true
  def footer? = false

  def show
    render @step
  end

  def update
    applicant.assign(step_params)

    if applicant.save(@step)
      applicant.advance!
      redirect_to onboarding_path(applicant.step)
    else
      render @step, status: :unprocessable_content
    end
  end

  def roll
    return redirect_to onboarding_path(@step) unless Onboarding::ROLLABLE_STEPS.include?(@step)

    applicant.roll!
    redirect_to onboarding_path(@step)
  end

  # Only remembered here; a stranger accepting still needs to sign in before
  # a project can actually be created.
  def accept
    applicant.accept!
    redirect_to onboarding_path(@step)
  end

  def finish
    return redirect_to onboarding_path(@step) unless applicant.accepted?

    current_user.update!(profile_public: ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false)
    current_user.advance_onboarding!
    Onboarding::Applicant.clear(session)
    redirect_to new_project_path, notice: "Quest taken. Let's start it."
  end

  private

  def applicant = @applicant ||= Onboarding::Applicant.new(session, current_user)

  # Step taken out of the allowlist rather than checked against it: `render
  # @step` below renders a template named by this value, and Brakeman can
  # verify a frozen-constant member isn't request-steerable.
  def set_step
    @step = Onboarding::STEPS.find { |step| step == params[:step].to_s }
    redirect_to onboarding_path(Onboarding::FIRST_STEP) if @step.nil?
  end

  def require_current_step!
    return if @step == applicant.step

    redirect_to onboarding_path(applicant.step)
  end

  def require_account!
    return if signed_in?

    session[:return_to] = onboarding_path(@step)
    redirect_to root_path, alert: "Sign in with Hack Club to take the quest. Prizes need somewhere to go."
  end

  def step_params
    @step == "character" ? params.expect(user: [ :character_name, :character_class ]) : {}
  end
end
