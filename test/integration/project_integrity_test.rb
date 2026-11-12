# frozen_string_literal: true

require "test_helper"

# Ways project review and shipping could go wrong: a reviewer answering devlogs on a submission flagged for admins,
# and a second ship request that loaded the project before the first one landed.
class ProjectIntegrityTest < ActionDispatch::IntegrationTest
  test "only an admin answers devlogs on a flagged submission" do
    project = create_shipped_project(hackatime_names: %w[thing])
    devlog = create_devlog(project)
    project.update_columns(flagged_at: Time.current)

    sign_in_as create_reviewer
    get review_project_path(project)
    File.write(Rails.root.join("tmp/screenshots/flagged_devlog_reviewer.html"), response.body)
    assert_not_includes response.body, review_project_devlog_path(project, devlog)

    patch review_project_devlog_path(project, devlog), params: { verdict: "approve" }
    assert devlog.reload.pending?

    sign_in_as create_user(admin: true)
    patch review_project_devlog_path(project, devlog), params: { verdict: "approve" }
    assert devlog.reload.approved?
  end

  test "a ship from a stale copy of the project doesn't ship it twice" do
    project = create_project
    stale = Project.find(project.id)

    assert project.ship!(actor: project.user)
    assert_not stale.ship!(actor: stale.user)

    assert_equal 1, project.events.where(kind: %i[shipped reshipped]).count
    assert_equal 1, project.ship_snapshots.count
  end
end
