# frozen_string_literal: true

require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  test "rejects a url smuggling a second scheme past a newline" do
    project = create_project
    project.repo_url = "https://ok.example\njavascript:alert(1)"

    assert_not project.valid?
    assert_includes project.errors[:repo_url].to_sentence, "single http"
  end

  test "rejects non-http schemes" do
    project = create_project

    [ "javascript:alert(1)", "data:text/html,x", "ftp://example.com", "/relative" ].each do |url|
      project.repo_url = url
      assert_not project.valid?, "#{url} should be rejected"
    end
  end

  test "each ship covers the stretch from the previous verdict to being handed in" do
    reviewer = create_user(admin: true)
    project = create_shipped_project
    project.user.update!(hackatime_start_on: Date.new(2026, 6, 1))
    project.reject!(reviewer: reviewer, reason: "Needs a demo.")
    rejected_at = project.events.where(kind: :rejected).sole.created_at
    project.update!(status: :draft)
    project.ship!(actor: project.user)

    first, second = project.reload.ship_history

    assert_equal Date.new(2026, 6, 1), first.window_start.to_date
    assert_equal first.shipped_at, first.window_end
    assert_equal rejected_at, second.window_start
    assert_equal second.shipped_at, second.window_end
  end

  test "a taken-down submission cannot be shipped, decided or edited by its owner" do
    project = create_shipped_project
    project.delete_by!(actor: create_user(admin: true))

    assert_not project.shippable?
    assert_not project.decidable?
    assert_not project.owner_editable?
  end

  test "taking one down works while submissions are locked" do
    project = create_project
    Setting.lock!

    assert project.delete_by!(actor: create_user(admin: true))
  end
end
