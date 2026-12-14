# frozen_string_literal: true

require "test_helper"

class CampaignShipEventsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @campaign = create_published_campaign
    @campaign.steps.order(:position).first.update!(requirement: 2, min_hours: 5, descriptor: "Ship a project (5h+)")
    @enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    @step = @enrollment.current_step
    @reviewer = create_reviewer
  end

  def release_round(project, hours:)
    project.reload.ship!(actor: project.user) unless project.submitted?
    record_ship_hours(project.reload, seconds: hours * 3600)
    project.devlogs.pending.each { it.approve!(reviewer: @reviewer) }
    project.approve!(reviewer: @reviewer, message: "Nice.", justification: "Checked.",
                     hours: project.next_hour_review(reviewer: @reviewer))
    project.reload
  end

  test "one project shipped twice for 6h each counts as two ships and finishes the step" do
    project = create_shipped_project(user: @user)

    release_round(project, hours: 6)
    assert_equal 1, @enrollment.reload.progress_on(@step)

    release_round(project, hours: 6)
    assert_equal 2, @enrollment.reload.progress_on(@step)
    assert @enrollment.step_completions.exists?(campaign_step: @step)
    assert_equal 2, project.hour_reviews.live.count

    sign_in_as @user
    get map_region_path(@campaign.region_id)
    assert_response :success
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign_ship_events_done.html"), response.body)
  end

  test "a 2h reship does not count toward a 5h step" do
    project = create_shipped_project(user: @user)
    release_round(project, hours: 6)

    release_round(project, hours: 2)

    assert_equal [ 6 * 3600, 2 * 3600 ], project.hour_reviews.live.order(:created_at).pluck(:approved_seconds)
    assert_equal 1, @enrollment.reload.progress_on(@step)
    assert_not @enrollment.step_completions.exists?(campaign_step: @step)
  end

  test "a reverted ship stops counting, so revert and reship is still one ship" do
    project = create_shipped_project(user: @user)
    release_round(project, hours: 6)
    assert_equal 1, @enrollment.reload.progress_on(@step)

    assert project.revert!(actor: create_user(admin: true), reason: "Hours were padded.")
    assert_equal 0, @enrollment.reload.progress_on(@step)

    release_round(project, hours: 6)
    assert_equal 1, @enrollment.reload.progress_on(@step)
    assert_not @enrollment.step_completions.exists?(campaign_step: @step)
  end

  test "a single 10h ship counts once" do
    release_round(create_shipped_project(user: @user), hours: 10)

    assert_equal 1, @enrollment.reload.progress_on(@step)
  end

  test "a step with no minimum counts any approved ship, as before" do
    CampaignStep.find(@step.id).update!(min_hours: nil, requirement: 1)
    assert_nil @step.reload.min_hours

    release_round(create_shipped_project(user: @user), hours: 1)

    assert @enrollment.reload.step_completions.exists?(campaign_step: @step)
  end

  test "the current ship step shows its minimum and that reships count" do
    sign_in_as @user
    get map_region_path(@campaign.region_id)

    assert_select ".campaign-scene__hint", text: /5h\+ each/
    assert_select ".campaign-scene__hint",
                  text: "Each ship of at least 5 hours counts once it passes ship certification, reships included."
    File.write(Rails.root.join("tmp/screenshots/campaign_ship_step_minimum.html"), response.body)
  end

  test "a minimum hours value is dropped from a step that isn't a ship" do
    step = @campaign.steps.create!(position: 9, kind: :write_devlogs, descriptor: "Write a devlog", min_hours: 5)

    assert_nil step.min_hours
  end
end
