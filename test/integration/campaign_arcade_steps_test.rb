# frozen_string_literal: true

require "test_helper"
require_relative "../support/arcade_seeds"

# Ways these steps could count wrongly: a run of another game or board size, a lost run counting as beaten,
# a game that can't be won counting as beaten, a run short of its target, a Harbor Lights target read as
# "at least" instead of "at most", a run finished before the member reached the step, one run counting
# twice, a step saved with a target but no game, and a campaign published while some members can't open
# the Fairgrounds.
class CampaignArcadeStepsTest < ActionDispatch::IntegrationTest
  include ArcadeSeeds

  ARTIFACTS = Rails.root.join("tmp/screenshots/campaign-arcade-steps")
  LIGHTS = JSON.parse(Rails.root.join("test/fixtures/files/arcade/lights.json").read)
  TIDE = JSON.parse(Rails.root.join("test/fixtures/files/arcade/tide.json").read)["runs"].index_by { it["name"] }
  CRATES = JSON.parse(Rails.root.join("test/fixtures/files/arcade/crates.json").read)["runs"].index_by { it["name"] }

  setup { Flipper.enable(:fairgrounds) }
  teardown { Flipper.disable(:fairgrounds) }

  setup do
    @player = create_user(username: "player")
    sign_in_as(@player)
    FileUtils.mkdir_p(ARTIFACTS)
  end

  def enrol_on(kind, requirement: 1, position: 1, **attrs)
    campaign = create_published_campaign
    @step = campaign.steps.find_by!(position: position)
    @step.update!(kind: kind, requirement: requirement, descriptor: "Visit the Fairgrounds", **attrs)
    @enrollment = CampaignEnrollment.start!(user: @player, campaign: campaign.reload)
  end

  def play_tide(name)
    run = TIDE.fetch(name)
    finish_arcade(play_arcade("tide", run["moves"], seed: run["seed"], played: 1.minute), run["moves"])
    assert_response :success
  end

  def play_crates
    run = CRATES.fetch("short")
    finish_arcade(play_arcade("crates", run["moves"], seed: run["seed"]), run["moves"])
    assert_response :success
  end

  def play_lights
    run_id = play_arcade("lights", [], seed: LIGHTS["seed"], variant: LIGHTS["variant"], played: 1.minute)
    finish_arcade(run_id, LIGHTS["moves"])
    assert_response :success
  end

  def counted = @enrollment.step_actions.reload.count

  def done? = @enrollment.reload.done?(@step)

  def save_progress(name)
    File.write(ARTIFACTS.join("#{name}.json"),
               JSON.pretty_generate(finish: response.parsed_body, runs: @player.arcade_runs.order(:id).as_json,
                                    actions: @enrollment.step_actions.reload.as_json,
                                    completions: @enrollment.step_completions.reload.as_json))
  end

  test "a play step counts each finished run of any game once" do
    enrol_on(:play_arcade_game, requirement: 2)

    play_tide("loss")
    assert_equal 1, counted
    assert_not done?

    play_crates
    assert_equal 2, counted
    assert done?
    save_progress("play-any-game")
  end

  test "a step for one game and board size ignores the others" do
    enrol_on(:play_arcade_game, arcade_game: "lights", arcade_variant: "large")

    play_tide("loss")
    play_lights
    assert_equal 0, counted

    @step.update!(arcade_variant: nil)
    play_lights
    assert_equal 1, counted
    assert done?
  end

  test "a beat step counts only a won run of a game that can be won" do
    enrol_on(:beat_arcade_game)

    play_tide("loss")
    play_crates
    assert_equal 0, counted

    play_tide("win")
    assert_equal 1, counted
    assert done?
    save_progress("beat")
  end

  test "a target step counts a run that reaches the target" do
    enrol_on(:reach_arcade_target, arcade_game: "tide", arcade_target: 10_000)

    play_tide("win")
    cleared = @player.arcade_runs.sole.cleared
    assert_operator cleared, :>, 0
    assert_equal 0, counted

    @step.update!(arcade_target: cleared)
    play_tide("win")
    assert_equal 1, counted
    assert done?
    save_progress("target-tide")
  end

  test "a Harbor Lights target is the most taps allowed" do
    taps = LIGHTS["moves"].size
    enrol_on(:reach_arcade_target, arcade_game: "lights", arcade_target: taps - 1)

    play_lights
    assert_equal 0, counted

    @step.update!(arcade_target: taps)
    play_lights
    assert_equal 1, counted
    assert done?
  end

  test "a run finished before the member reaches the step doesn't count" do
    enrol_on(:play_arcade_game, position: 2)

    play_tide("loss")
    assert_equal 0, counted
  end

  test "the step keeps only the fields its kind uses and refuses a goal its game can't meet" do
    step = create_published_campaign.steps.first

    step.update!(kind: :play_arcade_game, arcade_game: "tide", arcade_variant: "large", arcade_target: 5)
    assert_equal [ "tide", nil, nil ], [ step.arcade_game, step.arcade_variant, step.arcade_target ]

    assert_not step.update(kind: :reach_arcade_target, arcade_game: "", arcade_target: 5)
    assert_not step.update(kind: :reach_arcade_target, arcade_game: "tide", arcade_target: 0)
    assert_not step.update(kind: :beat_arcade_game, arcade_game: "crates")
    assert_not step.update(kind: :play_arcade_game, arcade_game: "lights", arcade_variant: "huge")

    step.update!(kind: :ship_project, arcade_game: "tide")
    assert_nil step.arcade_game
  end

  test "a campaign with a Fairgrounds step publishes only when the flag is on for everyone" do
    campaign = create_published_campaign
    campaign.steps.create!(position: 3, kind: :play_arcade_game, descriptor: "Visit the Fairgrounds")
    campaign.unpublish!

    Flipper.disable(:fairgrounds)
    Flipper.enable_actor(:fairgrounds, @player)
    assert_not campaign.publish!
    assert_includes campaign.errors.full_messages.to_sentence, "fairgrounds flag"

    Flipper.enable(:fairgrounds)
    assert Campaign.find(campaign.id).publish!
  end
end
