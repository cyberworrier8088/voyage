# frozen_string_literal: true

# The way in's half of the script: which scenario is playing, who is in it, and
# which of the sentences the file offers applies to the person reading.
#
# No copy lives here. Every string comes out of `config/scenes/onboarding.yml`;
# what is here is the deciding, which has rules behind it and belongs in Ruby.
module OnboardingHelper
  # Cast for this request: the file's stranger becomes whoever is signed in the
  # moment they say who they are.
  def script = @script ||= Onboarding.script(current_user)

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
    when "abilities"
      shape = Onboarding.ability_shape(user)
      return if shape.nil?

      script.beat(:abilities_answered, appraisal: ability_appraisal(shape))
    end
  end

  # His answer to the quest: he remarks on what was put on the table rather than
  # reading it back, and the links are the only part of it a man who has not seen
  # the code can honestly judge.
  def quest_appraisal(project)
    named = if project.demo_url.present? then :demo
    elsif project.repo_url.present? then :repo
    else :none
    end

    script.fragment(:quest_appraisal, named)
  end

  private

  # A bit of everything, or the one or two things out in front, and never a number,
  # because you just spent a minute on that form and having it read back at you
  # is a receipt rather than a reply.
  def ability_appraisal(shape)
    return script.fragment(:ability_appraisal, :generalist) if shape == :generalist

    script.fragment(:ability_appraisal, :leaders, leaders: shape.to_sentence)
  end
end
