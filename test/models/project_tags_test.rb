# frozen_string_literal: true

require "test_helper"

# The type and platform tags a submission is handed in with.
class ProjectTagsTest < ActiveSupport::TestCase
  test "a ship without a type is refused" do
    project = create_project(project_type: nil, platforms: [])

    error = assert_raises(ActiveRecord::RecordInvalid) { project.ship!(actor: project.user) }

    assert_match(/project type is needed to ship/i, error.message)
    assert project.reload.draft?
  end

  test "software has to name at least one platform" do
    project = create_project(project_type: nil, platforms: [])

    error = assert_raises(ActiveRecord::RecordInvalid) do
      project.ship!(actor: project.user, tags: { project_type: "software", platforms: [] })
    end

    assert_match(/platforms is needed to ship/i, error.message)
  end

  test "hardware ships with no platforms and drops any that were posted" do
    project = create_project(project_type: nil, platforms: [])

    assert project.ship!(actor: project.user, tags: { project_type: "hardware", platforms: %w[web] })
    project.reload

    assert project.hardware?
    assert_empty project.platforms
  end

  test "the tags posted with a ship are what gets stored" do
    project = create_project(project_type: nil, platforms: [])

    assert project.ship!(actor: project.user,
                         tags: { project_type: "software", platforms: [ "web", "", "linux", "web" ] })

    assert_equal %w[web linux], project.reload.platforms
    assert_equal [ "Web (playable in a browser)", "Linux" ], project.platform_labels
  end

  test "a platform that does not exist is refused" do
    project = create_project(project_type: nil, platforms: [])

    error = assert_raises(ActiveRecord::RecordInvalid) do
      project.ship!(actor: project.user, tags: { project_type: "software", platforms: %w[amiga] })
    end

    assert_match(/amiga/, error.message)
  end

  test "a reship with no tags posted keeps the ones already recorded" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")

    assert project.reload.ship!(actor: project.user, tags: {})

    assert project.reload.software?
    assert_equal %w[web], project.platforms
  end

  test "a draft is allowed to carry no tags" do
    project = create_project(project_type: nil, platforms: [])

    assert project.valid?
    assert project.update(title: "Renamed")
  end
end
