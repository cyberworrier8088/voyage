# frozen_string_literal: true

# Deciding which scenario/copy applies for the current onboarding step. No
# copy lives here — every string comes from config/scenes/onboarding.yml.
module OnboardingHelper
  # `applicant.record`, not `current_user`: this plays before sign-in, when
  # answers live in the session rather than a row.
  def script = @script ||= Onboarding.script(applicant.record)

  # Only the immediately preceding step's answer — replaying everything said
  # so far reads as the scene losing its place, not remembering it.
  def last_answer(user, before:)
    behind = Onboarding::STEPS[Onboarding::STEPS.index(before).to_i - 1]

    answer_line(user, behind) if behind && behind != before
  end

  # A `Dialogue::Line`, or nil if the step has not been answered.
  def answer_line(user, step)
    case step
    when "character"
      return if user.character_name.blank?

      script.beat(:character_answered, name: user.character_name,
                                       character_class: user.character_class,
                                       guild: user.guild)
    end
  end
end
