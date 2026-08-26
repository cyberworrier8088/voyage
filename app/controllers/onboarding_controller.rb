# frozen_string_literal: true

# Onboarding: two steps, played as a scene.
#
# It runs signed out, because asking for an account before anybody has said
# what this is loses most people before they start. `Onboarding::Applicant` holds a
# visitor's answers until there is a row to write them to. For somebody signed
# in the step is one integer column that `require_onboarding!` reads.
class OnboardingController < ApplicationController
  skip_before_action :require_authentication!

  before_action :set_step
  # `update` is guarded too: a stale tab re-posting an earlier step's form
  # must not call `advance!` again and walk the account past steps it never
  # saw. The repost lands on the step the applicant is actually on.
  before_action :require_current_step!, only: %i[show update finish]
  before_action :require_account!, only: :finish

  helper_method :applicant

  def onboarding_exempt? = true

  # The sidebar's destinations all point at places you cannot go yet. Its corner
  # links stay: settings and sign-out are not part of the flow.
  def sidebar_links? = false

  # Played on a stage the size of the window: the padded column would frame it,
  # and the footer would hang a scrollbar off a scene one screen tall.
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

  # Server-side and a plain form post, so the button works with no JavaScript
  # and cannot invent a character the form would refuse.
  def roll
    return redirect_to onboarding_path(@step) unless Onboarding::ROLLABLE_STEPS.include?(@step)

    applicant.roll!
    redirect_to onboarding_path(@step)
  end

  # Remembered rather than acted on: the project itself is made in the app.
  # A stranger may say yes but cannot finish, so saying it is what puts the
  # sign-in in front of them, with the answer held in the session meanwhile.
  def accept
    applicant.accept!
    redirect_to onboarding_path(@step)
  end

  def finish
    return redirect_to onboarding_path(@step) unless applicant.accepted?

    # Public by default is only honest if the switch was in front of them, so
    # it is answered on the last screen rather than discovered later.
    current_user.update!(profile_public: ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false)
    current_user.advance_onboarding!
    Onboarding::Applicant.clear(session)
    # Straight at the quest rather than the map: the map comes after the
    # project exists, and opens by pointing at it, ticked.
    redirect_to new_project_path, notice: "Quest taken. Let's start it."
  end

  private

  def applicant = @applicant ||= Onboarding::Applicant.new(session, current_user)

  # Taken *out of* the allowlist rather than checked against it. Both are
  # equally safe, but `render @step` two methods up renders a template named by
  # this value, and a reader — Brakeman included — can see that a member of a
  # frozen constant is not a path the request can steer.
  def set_step
    @step = Onboarding::STEPS.find { |step| step == params[:step].to_s }
    redirect_to onboarding_path(Onboarding::FIRST_STEP) if @step.nil?
  end

  # A step you have walked past is a bookmark, not an error.
  def require_current_step!
    return if @step == applicant.step

    redirect_to onboarding_path(applicant.step)
  end

  # The one wall, and it is at the end: everything before this is readable by
  # a stranger.
  def require_account!
    return if signed_in?

    session[:return_to] = onboarding_path(@step)
    redirect_to root_path, alert: "Sign in with Hack Club to take the quest. Prizes need somewhere to go."
  end

  def step_params
    @step == "character" ? params.expect(user: [ :character_name, :character_class ]) : {}
  end
end
