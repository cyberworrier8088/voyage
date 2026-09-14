# frozen_string_literal: true

module OnboardingHelper
  # `applicant.record`, not `current_user`: this plays before sign-in, when answers live in the session.
  def script = @script ||= Onboarding.script(applicant.record)

  def last_answer(user, before:)
    behind = Onboarding::STEPS[Onboarding::STEPS.index(before).to_i - 1]

    answer_line(user, behind) if behind && behind != before
  end

  def answer_line(user, step)
    case step
    when "character"
      return if user.username.blank?

      script.beat(:character_answered, name: "@#{user.username}",
                                       character_class: user.character_class,
                                       guild: user.guild)
    end
  end
end
