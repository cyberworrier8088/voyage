# frozen_string_literal: true

# Onboarding's half of the script: which scenario is playing, who is in it, and
# which of the sentences the file offers applies to the person reading.
#
# No copy lives here. Every string comes out of `config/scenes/onboarding.yml`;
# what is here is the deciding, which has rules behind it and belongs in Ruby.
module OnboardingHelper
  # Cast for this request: the file's stranger becomes whoever turned up, the
  # moment they say who they are. `applicant.record` and not `current_user`,
  # because the scene plays for somebody who has not signed in yet and their
  # answers are in the session rather than in a row.
  def script = @script ||= Onboarding.script(applicant.record)

  # The answer to the step just behind this one, replayed as its opening beat.
  #
  # Only that one. Replaying everything said so far means introducing yourself
  # again two screens after you did it, which reads as the scene having lost its
  # place rather than as it remembering.
  def last_answer(user, before:)
    behind = Onboarding::STEPS[Onboarding::STEPS.index(before).to_i - 1]

    answer_line(user, behind) if behind && behind != before
  end

  # A `Dialogue::Line`, or nil if the step has not been answered. Which side it
  # comes from is the file's business: what you told him about yourself is yours
  # to say, and what he made of it is his.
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
