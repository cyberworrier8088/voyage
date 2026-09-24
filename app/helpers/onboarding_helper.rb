# frozen_string_literal: true

module OnboardingHelper
  # `applicant.record`, not `current_user`: this plays before sign-in, when answers live in the session.
  def script = @script ||= Onboarding.script(applicant.record)

  def answered?(user, step)
    step == "character" && user.experience_level.present?
  end
end
