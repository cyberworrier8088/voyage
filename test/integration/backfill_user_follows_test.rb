# frozen_string_literal: true

require "test_helper"
require Rails.root.join("db/migrate/20261210021019_backfill_user_follows_from_project_follows")

class BackfillUserFollowsTest < ActiveSupport::TestCase
  def approved_project(user)
    project = create_project(user: user)
    project.update!(status: :approved)
    project
  end

  def backfill = BackfillUserFollowsFromProjectFollows.new.up

  test "a project follow becomes a follow of its owner and completes a follow_user step" do
    campaign = create_published_campaign
    campaign.steps.first.update!(kind: :follow_user, descriptor: "Follow a user")
    follower = create_user(username: "quirrel")
    owner = create_user(username: "zote")
    project = approved_project(owner)
    project_follow = follower.follows.create!(followable: project)
    project_follow.update_columns(created_at: 3.days.ago)
    enrollment = CampaignEnrollment.start!(user: follower, campaign: campaign.reload)

    assert_no_difference -> { Notification.where(user: owner).count } do
      backfill
    end

    user_follow = follower.follows.find_by!(followable: owner)
    assert_in_delta project_follow.created_at, user_follow.created_at, 1
    assert follower.follows.exists?(followable: project)
    assert enrollment.reload.done?(campaign.steps.first)
    assert_equal owner, enrollment.step_actions.sole.subject

    path = Rails.root.join("tmp/screenshots/backfill_user_follows.json")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, JSON.pretty_generate(follower.follows.reload.map { it.slice(:followable_type, :followable_id, :created_at) }))
  end

  test "two projects by one owner make one follow, and existing or hidden owners are skipped" do
    follower = create_user(username: "quirrel")
    owner = create_user(username: "zote")
    early, late = 2.times.map { approved_project(owner) }
    follower.follows.create!(followable: late).update_columns(created_at: 1.day.ago)
    follower.follows.create!(followable: early).update_columns(created_at: 5.days.ago)

    already = create_user(username: "myla")
    follower.follows.create!(followable: approved_project(already))
    follower.follows.create!(followable: already)

    hidden = create_user(username: "tiso")
    follower.follows.create!(followable: approved_project(hidden))
    hidden.update_columns(username: nil)

    backfill
    backfill

    follows = follower.follows.where(followable_type: "User")
    assert_equal [ owner, already ].sort_by(&:id), follows.map(&:followable).sort_by(&:id)
    assert_in_delta 5.days.ago, follows.find_by!(followable: owner).created_at, 60
  end
end
