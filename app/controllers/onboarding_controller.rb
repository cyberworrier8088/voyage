# frozen_string_literal: true

# The way in: three steps, played as a scene. The last one asks for a first
# project without leaving the stage: the same four fields the submission form
# calls "the work", saved as a real draft.
#
# There is no wizard object and no state machine gem. The step lives in one
# integer column on the user, `require_onboarding!` reads it, and this
# controller writes it.
class OnboardingController < ApplicationController
  before_action :set_step
  before_action :require_current_step!, only: %i[show quest finish]
  before_action :set_quest, only: %i[show quest finish], if: :last_step?

  # Otherwise `require_onboarding!` would redirect this controller to itself.
  def onboarding_exempt? = true

  # The flow is its own thing: the rail's destinations all point at places you
  # cannot go yet. Its keys stay, because settings and the way out are not part of the
  # flow and should not be hostage to it.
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
    current_user.assign_attributes(step_params)

    # Saved in the context named for the step, so a character submission is
    # never judged against the ability rules and vice versa.
    if current_user.save(context: :"#{@step}_step")
      current_user.advance_onboarding!
      redirect_to onboarding_path(current_user.onboarding_step)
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

    current_user.update!(random_for(@step))
    redirect_to onboarding_path(@step)
  end

  # The last step's answer. `:the_work` is what lets a draft exist before there
  # is a screenshot to attach to it. See `Project#the_work_only?`.
  def quest
    return redirect_to onboarding_path(@step) if @quest.persisted?

    @quest = current_user.projects.new(quest_params)

    if @quest.save(context: :the_work)
      redirect_to onboarding_path(@step)
    else
      render @step, status: :unprocessable_content
    end
  end

  def finish
    return redirect_to onboarding_path(@step) unless @quest.persisted?

    # Answered on the last screen, which is also where the page is described.
    # Public by default is only honest if the switch was in front of them, so
    # it is set here rather than left to be discovered on the page itself.
    current_user.update!(profile_public: ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false)
    current_user.advance_onboarding!
    # Out onto the home screen rather than straight into the draft they just
    # made. It is the first time they have seen the app at all, and it is where
    # the walkthrough runs; the draft is one press away on the card that tells
    # them to go and finish it.
    redirect_to overview_path, notice: "Draft saved. Add a screenshot and the hours, then ship it."
  end

  private

  def set_step
    @step = params[:step].to_s
    redirect_to onboarding_path(Onboarding::FIRST_STEP) unless Onboarding::STEPS.include?(@step)
  end

  # Arriving at a step you have walked past, or one you have not earned, is a
  # bookmark or a back button rather than an error.
  def require_current_step!
    return if @step == current_user.onboarding_step

    redirect_to onboarding_path(current_user.onboarding_step)
  end

  def last_step? = @step == Onboarding::LAST_STEP

  # An unsaved project when there is none yet, so `persisted?` is the single
  # question the last step branches on: the brief, or Aldren's reply to it.
  def set_quest
    @quest = current_user.projects.newest_first.first || current_user.projects.new
  end

  def quest_params = params.expect(project: [ :title, :description, :repo_url, :demo_url ])

  def step_params
    case @step
    when "character"
      params.expect(user: [ :character_name, :character_class ])
    when "abilities"
      params.expect(user: Onboarding::ABILITY_KEYS)
    else
      {}
    end
  end

  def random_for(step)
    step == "abilities" ? Onboarding.random_abilities : Onboarding.random_character
  end
end
