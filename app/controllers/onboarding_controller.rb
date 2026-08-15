# frozen_string_literal: true

# The way in: two steps, played as a scene. Who you are, and then the offer of
# a first quest, which you can take or say you are nervous about.
#
# It runs signed out. Everything up to the moment somebody accepts is a
# conversation, and asking a teenager to hand over an account before anybody
# has told them what this is loses most of them at the door. `Onboarding::WayIn`
# is what holds a visitor's answers until there is a row to write them to;
# taking the quest is the one act that needs a Hack Club Auth account, and it
# says so on the button.
#
# There is no wizard object and no state machine gem. For somebody signed in
# the step lives in one integer column, `require_onboarding!` reads it, and this
# controller writes it.
class OnboardingController < ApplicationController
  # The whole point: the scene plays for a stranger.
  skip_before_action :require_authentication!

  before_action :set_step
  before_action :require_current_step!, only: %i[show finish]
  before_action :require_account!, only: :finish

  helper_method :way_in

  # Otherwise `require_onboarding!` would redirect this controller to itself.
  def onboarding_exempt? = true

  # The flow is its own thing: the rail's destinations all point at places you
  # cannot go yet. Its keys stay, because settings and the way out are not part
  # of the flow and should not be hostage to it.
  def rail_links? = false

  # And it is played on a stage the size of the window. The padded column would
  # frame it, and the footer would hang a scrollbar off the bottom of a scene
  # that is exactly one screen tall.
  def full_bleed? = true
  def footer? = false

  def show
    render @step
  end

  def update
    way_in.assign(step_params)

    if way_in.save(@step)
      way_in.advance!
      redirect_to onboarding_path(way_in.step)
    else
      render @step, status: :unprocessable_content
    end
  end

  # Rolls the step's choices and saves them, then puts the participant back on
  # the step to look at what they got. Server-side and a plain form post, so
  # the button works with no JavaScript and cannot invent a character the form
  # would refuse. `Onboarding` decides both.
  def roll
    return redirect_to onboarding_path(@step) unless Onboarding::ROLLABLE_STEPS.include?(@step)

    way_in.roll!
    redirect_to onboarding_path(@step)
  end

  # Taking the quest. Remembered rather than acted on: nothing is built here,
  # and the project itself is made in the app, on the board, where the tour
  # ends up pointing.
  #
  # A stranger may say yes. What they cannot do is finish, so saying it is what
  # puts the sign-in in front of them, with the answer they have already given
  # held in the session until they come back with an account to write it to.
  def accept
    way_in.accept!
    redirect_to onboarding_path(@step)
  end

  def finish
    return redirect_to onboarding_path(@step) unless way_in.accepted?

    # Answered on the last screen, which is also where the page is described.
    # Public by default is only honest if the switch was in front of them, so
    # it is set here rather than left to be discovered on the page itself.
    current_user.update!(profile_public: ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false)
    current_user.advance_onboarding!
    Onboarding::WayIn.clear(session)
    # Straight at the quest rather than at the map. He has just handed them one
    # thing to do, and a tour of the furniture between saying yes and doing it
    # is a tour nobody remembers. The map comes after the project exists, and
    # opens by pointing at it, ticked.
    redirect_to new_project_path, notice: "Quest taken. Let's start it."
  end

  private

  def way_in = @way_in ||= Onboarding::WayIn.new(session, current_user)

  def set_step
    @step = params[:step].to_s
    redirect_to onboarding_path(Onboarding::FIRST_STEP) unless Onboarding::STEPS.include?(@step)
  end

  # Arriving at a step you have walked past, or one you have not earned, is a
  # bookmark or a back button rather than an error.
  def require_current_step!
    return if @step == way_in.step

    redirect_to onboarding_path(way_in.step)
  end

  # The one wall in the flow, and it is at the end of it rather than the start:
  # a quest is a promise to somebody, and there is nobody to promise until
  # there is an account. Everything before this point is readable by a stranger.
  def require_account!
    return if signed_in?

    session[:return_to] = onboarding_path(@step)
    redirect_to root_path, alert: "Take the quest with a Hack Club account, so the prizes have somewhere to go."
  end

  def step_params
    @step == "character" ? params.expect(user: [ :character_name, :character_class ]) : {}
  end
end
