# frozen_string_literal: true

require "application_system_test_case"

class MotionCaptureTest < ApplicationSystemTestCase
  OUT = Rails.root.join("tmp/a11y/motion")

  setup do
    FileUtils.mkdir_p(OUT)
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER", username: "quirrel", role: :super_admin)
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER",
                            username: "cornifer", tour_seen_at: nil)
    @project = create_project(user: @maker, title: "Wayward Compass", hackatime_names: %w[wayward-compass])
    @project.hackatime_links.first.update!(counted_seconds: 41_400, counted_at: Time.current)
  end

  test "a toast arriving" do
    sign_in_as(@maker)
    capture "toast", ".toast"
  end

  test "the ship moment" do
    @project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(@project)
    capture "ship", ".outcome"
  end

  test "an approval landing" do
    @project.ship!(actor: @maker)
    sign_in_as(@admin)
    visit review_project_path(@project)
    select "Approval", from: "review_kind"
    fill_in "review_decision[message]", with: "Approved. Clever work."
    fill_in "review_decision[justification]", with: "Commits match the hours. Demo runs."
    click_on "Approve"
    capture "approve", ".toast"
  end

  test "coins earned showing up" do
    @project.ship!(actor: @maker)
    @project.approve!(reviewer: @admin, message: "Approved.", justification: "Checks out.")
    sign_in_as(@maker)
    visit overview_path
    capture "coins", ".account__coins"
  end

  test "a quest completing" do
    sign_in_as(@maker)
    visit overview_path
    assert_selector ".tour__card"
    page.execute_script(<<~JS)
      const tour = document.querySelector(".tour")
      const controller = window.Stimulus.getControllerForElementAndIdentifier(tour, "tour")
      controller.index = controller.steps.length - 1
      controller.draw()
    JS
    assert_no_selector ".quests__task--done", text: /tutorial/i
    click_on "Done"
    assert_selector ".quests__task--done", text: /tutorial/i, wait: 10
    capture "quest", ".quests__task--done"
  end

  private

  def capture(name, selector)
    assert_selector selector, wait: 10
    [ 0, 120, 300 ].each_with_index do |ms, index|
      sleep((ms - [ 0, 0, 120 ][index]) / 1000.0) if ms.positive?
      page.save_screenshot(OUT.join("#{name}-#{ms}.png"))
    end

    settle_the_screen(timeout: 3)
    assert_empty running_animations.reject { |a| a.match?(/breathe|pulse|caret|sweep/) },
                 "#{name} is still moving after a travel"
  end

  def running_animations
    page.evaluate_script(<<~JS)
      document.getAnimations().filter((a) => a.playState === "running")
        .map((a) => (a.animationName || a.transitionProperty || "transition") + " on " +
                    a.effect.target.tagName.toLowerCase() + "." + [...a.effect.target.classList].slice(0, 2).join("."))
    JS
  end
end
