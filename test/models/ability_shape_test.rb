# frozen_string_literal: true

require "test_helper"

# The one piece of judgement in `Onboarding`: turning four numbers into
# something a person would actually say about you. The integration tests cover
# the two lines it produces; these cover where the line between them falls.
#
# Not `OnboardingTest` — the integration test for the flow already has that
# name, and two classes of the same name with different superclasses is a load
# error rather than a merge.
class AbilityShapeTest < ActiveSupport::TestCase
  def user_with(**spread) = create_newcomer(**spread)

  test "the ability out in front is the one he names" do
    assert_equal [ "Might" ], Onboarding.ability_shape(user_with(might: 5, craft: 2, wits: 2, spirit: 1))
  end

  test "a tie at the top names both" do
    assert_equal [ "Craft", "Wits" ],
                 Onboarding.ability_shape(user_with(might: 1, craft: 4, wits: 4, spirit: 1))
  end

  # A point of daylight between the best and the worst is not a specialism, and
  # neither is being joint-best at three things.
  test "a flat spread is a jack of all trades" do
    assert_equal :generalist, Onboarding.ability_shape(user_with(might: 3, craft: 3, wits: 2, spirit: 2))
  end

  test "leading at three of the four is a jack of all trades" do
    assert_equal :generalist, Onboarding.ability_shape(user_with(might: 3, craft: 3, wits: 3, spirit: 1))
  end

  test "nothing to say until every ability has a number" do
    assert_nil Onboarding.ability_shape(user_with(might: 5, craft: 2, wits: 2))
  end

  # Whatever the dice hand out, he has a line for it — the roll cannot land on
  # a spread the appraisal has no answer to.
  test "every rolled spread reads as something" do
    20.times do
      assert_not_nil Onboarding.ability_shape(user_with(**Onboarding.random_abilities))
    end
  end
end
