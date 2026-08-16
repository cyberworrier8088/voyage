# frozen_string_literal: true

require "test_helper"

module Reviews
  class PaceTest < ActiveSupport::TestCase
    # The single most important behaviour here. An empty program has no idea
    # how long review takes, and the only honest thing to put on the page in
    # that case is nothing.
    test "with nothing decided it declines to answer" do
      assert_not_predicate Pace.call(create_shipped_project), :known?
    end

    test "it still declines below the minimum sample" do
      (Pace::MINIMUM - 1).times { decide_after(2.hours) }

      assert_not_predicate Pace.call(create_shipped_project), :known?
    end

    test "with enough decided it reports the median" do
      Pace::MINIMUM.times { decide_after(3.hours) }

      result = Pace.call(create_shipped_project)

      assert_predicate result, :known?
      assert_in_delta 3.hours.to_i, result.typical_seconds, 60
    end

    # A median and not a mean, so one submission that sat over a long weekend
    # does not become everybody's answer.
    test "one outlier does not move the number" do
      4.times { decide_after(1.hour) }
      decide_after(200.hours)

      assert_in_delta 1.hour.to_i, Pace.call(create_shipped_project).typical_seconds, 60
    end

    # --- The queue ----------------------------------------------------------

    test "it counts what is genuinely ahead, oldest first" do
      2.times { |n| create_shipped_project.update_column(:shipped_at, (5 - n).hours.ago) }
      mine = create_shipped_project
      mine.update_column(:shipped_at, 1.hour.ago)

      assert_equal 2, Pace.call(mine.reload).ahead
    end

    test "a decided submission is not in front of anybody" do
      2.times { decide_after(1.hour) }
      mine = create_shipped_project

      assert_equal 0, Pace.call(mine).ahead
    end

    test "a submission that is not in the queue has no position in it" do
      project = create_shipped_project
      project.approve!(reviewer: create_reviewer, message: "Done.", justification: nil)

      assert_nil Pace.call(project.reload).ahead
    end

    private

    # Ships, then decides, then backdates the ship so the gap between the two
    # is the one this test is describing.
    def decide_after(wait)
      project = create_shipped_project
      project.reject!(reviewer: create_reviewer, reason: "Not yet.")
      project.update_column(:shipped_at, project.events.where(kind: :rejected).last.created_at - wait)
      project
    end
  end
end
