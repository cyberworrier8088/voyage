# frozen_string_literal: true

class NextStepComponent < Ui::BaseComponent
  KINDS = %i[
    tutorial tutorial_stickers first_project connect_hackatime rejected draft aged_out in_review new_project
  ].freeze

  def initialize(user:, locked: false, **options)
    @user = user
    @locked = locked
    @options = options
  end

  private

  attr_reader :user

  def next_step = @next_step ||= NextStep.new(user)

  def step
    @step ||= if @locked
      NextStep::Step.new(kind: :locked, label: "Your submissions", href: helpers.projects_path,
                         body: Setting.current.default_locked_message)
    else
      next_step.first(KINDS)
    end
  end

  def projects = next_step.projects

  def wrapper_attrs = merge_attrs("next-step", @options)
end
