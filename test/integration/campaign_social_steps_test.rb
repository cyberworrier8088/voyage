# frozen_string_literal: true

require "test_helper"

# Ways these steps could count wrongly: a sticker on your own page, the same page twice, a one-way follow
# counting as mutual, only one side of a mutual follow being credited, a follow made for an earlier step
# blocking a mutual follow of the same person, a refused rainbow claim counting, a circuit week that ended
# before the step opened, a week with too few people, a missed week or a gap not breaking the streak, and a
# week still waiting on review breaking it when it shouldn't.
class CampaignSocialStepsTest < ActionDispatch::IntegrationTest
  def campaign_with(kind, requirement: 1, **attrs)
    campaign = create_published_campaign
    campaign.steps.first.update!(kind: kind, requirement: requirement, descriptor: "Do the thing", **attrs)
    campaign.reload
  end

  def save_actions(name, enrollments)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/#{name}.json"),
               JSON.pretty_generate(enrollments.map { { user: it.user.username, actions: it.step_actions.reload.as_json,
                                                        completions: it.step_completions.reload.as_json } }))
  end

  test "a guestbook sticker counts once per other person's page" do
    campaign = campaign_with(:leave_guestbook_sticker, requirement: 2)
    placer = create_user(username: "cornifer")
    enrollment = CampaignEnrollment.start!(user: placer, campaign: campaign)
    sign_in_as placer

    post guestbook_stickers_path(username: "cornifer"), params: { kind: "heart", x: "0.5", y: "0.5" }
    assert_equal 0, enrollment.step_actions.count

    create_user(username: "bramric")
    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart", x: "0.5", y: "0.5" }
    post guestbook_stickers_path(username: "bramric"), params: { kind: "yay", x: "0.2", y: "0.2" }
    assert_equal 1, enrollment.step_actions.count
    assert_not enrollment.reload.done?(campaign.steps.first)

    create_user(username: "quirrel")
    post guestbook_stickers_path(username: "quirrel"), params: { kind: "heart", x: "0.5", y: "0.5" }
    assert enrollment.reload.done?(campaign.steps.first)
    save_actions("campaign-guestbook-step", [ enrollment ])
  end

  test "a mutual follow counts for both people, and a one-way follow doesn't" do
    campaign = campaign_with(:mutual_follow)
    ada = create_user(username: "bramric")
    bex = create_user(username: "cornifer")
    ada_run = CampaignEnrollment.start!(user: ada, campaign: campaign)
    bex_run = CampaignEnrollment.start!(user: bex, campaign: campaign)

    sign_in_as ada
    post follows_path, params: { followable_type: "User", followable_id: bex.id }
    assert_equal 0, ada_run.step_actions.count + bex_run.step_actions.count

    sign_in_as bex
    post follows_path, params: { followable_type: "User", followable_id: ada.id }
    assert ada_run.reload.done?(campaign.steps.first)
    assert bex_run.reload.done?(campaign.steps.first)
    assert_equal bex, ada_run.step_actions.sole.subject
    assert_equal ada, bex_run.step_actions.sole.subject
    save_actions("campaign-mutual-follow-step", [ ada_run, bex_run ])
  end

  test "a follow made for a follow step still counts later toward a mutual follow of the same person" do
    campaign = create_published_campaign
    campaign.steps.first.update!(kind: :follow_user, descriptor: "Follow someone")
    campaign.steps.second.update!(kind: :mutual_follow, descriptor: "Follow back")
    ada = create_user(username: "bramric")
    bex = create_user(username: "cornifer")
    run = CampaignEnrollment.start!(user: ada, campaign: campaign.reload)

    ada.follows.create!(followable: bex)
    assert run.reload.done?(campaign.steps.first)

    bex.follows.create!(followable: ada)
    assert run.reload.done?(campaign.steps.second)
    assert_equal %w[follow_user mutual_follow], run.step_actions.order(:id).pluck(:kind)
  end

  test "finding the pot of gold counts, and a refused claim doesn't" do
    campaign = campaign_with(:find_rainbow_pot, requirement: 2)
    finder = create_user(username: "finder")
    enrollment = CampaignEnrollment.start!(user: finder, campaign: campaign)
    sign_in_as finder

    Setting.current.update!(map_weather: "clear")
    post rainbow_claim_path
    assert_equal 0, enrollment.step_actions.count

    Setting.current.update!(map_weather: "rainbow")
    post rainbow_claim_path
    post rainbow_claim_path
    assert_equal 1, enrollment.step_actions.count

    travel 1.week do
      Setting.current.update!(map_weather: "clear")
      Setting.current.update!(map_weather: "rainbow")
      post rainbow_claim_path
    end
    assert enrollment.reload.done?(campaign.steps.first)
    save_actions("campaign-rainbow-step", [ enrollment ])
  end

  test "a circuit streak counts consecutive weeks with enough people since the step opened" do
    campaign = campaign_with(:circuit_streak, requirement: 2, min_members: 3)
    ada, bex, cyd = %w[ada bex cyd].map { connected_user(username: it) }
    circuit = create_circuit(ada, bex, cyd)
    monday = CircuitWeek.current_starts_on

    week = ->(offset, status, counted: [ ada, bex, cyd ], left: []) do
      circuit.weeks.create!(starts_on: monday + 7 * offset, status: status, coins_per_member: 5).tap do |w|
        counted.each { w.members.create!(user: it, approved_at: Time.current) }
        left.each { w.members.create!(user: it, left_at: Time.current) }
      end
    end
    record = ->(w) { Campaigns::Progress.record!(user: ada, kind: :circuit_streak, subject: w) }
    step = campaign.steps.first

    before = week.(-1, :completed)
    travel_to monday.in_time_zone("UTC") + 2.days
    run = CampaignEnrollment.start!(user: ada, campaign: campaign)
    record.(before)
    assert_equal 0, run.progress_on(step)

    travel_to monday.in_time_zone("UTC") + 7.days + 1.hour
    record.(week.(0, :completed))
    assert_equal 1, run.progress_on(step)

    travel_to monday.in_time_zone("UTC") + 14.days + 1.hour
    record.(week.(1, :completed, counted: [ ada, bex ], left: [ cyd ]))
    assert_equal 0, run.progress_on(step)

    travel_to monday.in_time_zone("UTC") + 21.days + 1.hour
    record.(week.(2, :completed))
    assert_equal 1, run.progress_on(step)

    travel_to monday.in_time_zone("UTC") + 35.days + 1.hour
    record.(week.(4, :completed))
    assert_equal 1, run.progress_on(step), "week 3 is missing, so the streak restarts at week 4"

    travel_to monday.in_time_zone("UTC") + 42.days + 1.hour
    week.(5, :pending)
    travel_to monday.in_time_zone("UTC") + 49.days + 1.hour
    record.(week.(6, :completed))
    assert run.reload.done?(step), "a pending week is skipped, so weeks 4 and 6 make two"
    assert_equal step.requirement, run.progress_on(step)
    save_actions("campaign-circuit-streak-step", [ run ])
  ensure
    travel_back
  end

  test "a missed week breaks the streak" do
    campaign = campaign_with(:circuit_streak, requirement: 2, min_members: 2)
    ada, bex = %w[ada bex].map { connected_user(username: it) }
    circuit = create_circuit(ada, bex)
    monday = CircuitWeek.current_starts_on
    travel_to monday.in_time_zone("UTC") + 1.hour
    run = CampaignEnrollment.start!(user: ada, campaign: campaign)

    [ :completed, :missed, :completed ].each_with_index do |status, offset|
      circuit.weeks.create!(starts_on: monday + 7 * offset, status: status, coins_per_member: 5)
             .members.create!([ { user: ada }, { user: bex } ])
    end
    travel_to monday.in_time_zone("UTC") + 21.days + 1.hour
    Campaigns::Progress.record!(user: ada, kind: :circuit_streak, subject: circuit.weeks.last)
    assert_equal 1, run.progress_on(campaign.steps.first)
    assert_not run.reload.done?(campaign.steps.first)
  ensure
    travel_back
  end

  test "the minimum circuit size is checked on the step" do
    step = campaign_with(:circuit_streak).steps.first
    assert_equal Circuit::MIN_SIZE, step.min_members

    step.min_members = Circuit::MAX_SIZE + 1
    assert_not step.valid?
    assert_includes step.errors[:min_members], "must be between 2 and 5"

    step.update!(kind: :follow_user)
    assert_nil step.min_members
  end
end
