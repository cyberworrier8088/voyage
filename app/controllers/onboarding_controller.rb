# frozen_string_literal: true

class OnboardingController < ApplicationController
  skip_before_action :require_authentication!

  before_action :set_step, except: :start
  before_action :require_current_step!, only: %i[show update finish]
  before_action :require_account!, only: :finish

  helper_method :applicant

  def onboarding_exempt? = true

  def sidebar_links? = false

  def full_bleed? = true
  def footer? = false
  def curtain? = false

  def start
    email = params[:email].to_s.strip
    if email.match?(URI::MailTo::EMAIL_REGEXP)
      applicant.start!(email)
      redirect_to onboarding_path(step: Onboarding::FIRST_STEP)
    else
      redirect_to root_path, alert: "Add your email to start."
    end
  end

  def show
    render @step
  end

  def update
    applicant.assign(step_params)

    if applicant.save(@step)
      applicant.advance! unless @step == Onboarding::LAST_STEP
      redirect_to onboarding_path(applicant.step)
    else
      render @step, status: :unprocessable_content
    end
  end

  def accept
    applicant.accept!
    redirect_to onboarding_path(@step)
  end

  def finish
    return redirect_to onboarding_path(@step) unless applicant.accepted?

    current_user.update!(profile_public: ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false)
    current_user.advance_onboarding!
    Onboarding::Applicant.clear(session)
    redirect_to new_project_path, notice: "Quest taken. Time to start it."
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

  def require_account!
    return if signed_in?

    session[:return_to] = onboarding_path(@step)
    redirect_to root_path, alert: "Sign in with Hack Club to take the quest. Prizes need somewhere to go."
  end

  def step_params
    case @step
    when "character" then params.expect(user: [ :character_class ])
    when Onboarding::LAST_STEP then params.expect(user: [ :username ])
    end
  end
end
