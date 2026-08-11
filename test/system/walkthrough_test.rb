# frozen_string_literal: true

require "application_system_test_case"

# Renders every top-level page in a real browser and saves a screenshot of
# each. This is the evidence that the app boots and the design system actually
# paints — a green request-spec proves the ERB parsed, not that anyone can look
# at it.
#
# Screenshots land in tmp/screenshots/.
class WalkthroughTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))

    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER", verification_status: "verified",
                         ysws_eligible: true)
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")

    @project = create_project(user: @maker, title: "Wayward Compass",
                              description: "A pocket cartographer that redraws the map as you walk it. " \
                                            "Written over three weeks of very late nights.",
                              hackatime_names: %w[wayward-compass])
    @project.hackatime_links.first.update!(counted_seconds: 41_400, counted_at: Time.current)

    create_project(user: @maker, title: "Lumafly Lantern",
                   description: "A tiny lamp that follows your cursor.",
                   hackatime_names: %w[lantern])
  end

  test "walks the participant and admin surfaces" do
    visit root_path
    assert_selector "h1", text: Keep::NAME
    screenshot "01-home"

    sweep_the_hearth
    screenshot "01-home-sparks"

    # The map has no affordance to click — you just keep scrolling and the fire
    # dissolves into it — so the walkthrough scrolls the way a visitor would.
    scroll_to find("section#marchlands"), align: :top
    assert_selector "section#marchlands article.parchment", text: "Aldren"
    sleep 0.3
    screenshot "01b-home-marchlands"

    # Halfway down: the seam, where the ASCII and the map are both on screen.
    page.scroll_to(0, (page.evaluate_script("window.innerHeight") * 0.82).to_i)
    sleep 0.3
    screenshot "01c-home-seam"

    sign_in_as(@maker)

    assert_selector "h1", text: "Submissions"
    # The keys came in with the visitor, and the sign-in notice arrives as a
    # toast in the corner rather than as a band pushed into the page.
    assert_selector ".menu-bar button[aria-label='Settings']"
    assert_selector ".toast", text: "Welcome"
    screenshot "02-submissions"

    find(".toast button[aria-label='Dismiss notification']").click
    assert_no_selector ".toast"

    click_on "New submission"
    assert_selector "h1", text: "New submission"
    screenshot "03-new-submission"

    visit project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "04-submission"

    # Same browser, admin session.
    sign_in_as(@admin)
    visit admin_root_path
    assert_selector "h1", text: "The Court"
    screenshot "05-admin-overview"

    click_on "Users"
    assert_selector "h1", text: "Users"
    screenshot "06-admin-users"

    visit edit_admin_user_path(@maker)
    assert_selector "h1", text: "Cornifer"
    screenshot "07-admin-user-edit"

    visit admin_project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "08-admin-submission"
  end

  test "the front gate's keys open one panel at a time" do
    Setting.current.update!(patch_notes: "Round two is open. Bring something finished.")

    visit root_path
    assert_no_selector "[role=dialog]", visible: true

    find("button[aria-label='Patch notes']").click
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"
    screenshot "10-home-patch-notes"

    # Opening another key has to put the first one away — they share a corner.
    find("button[aria-label='Settings']").click
    assert_no_selector "[role=dialog][aria-label='Patch notes']", visible: true
    assert_selector "[role=dialog][aria-label='Settings']"
    screenshot "11-home-settings"

    # The dot is the "you have not read this" mark, so opening the notes once
    # has to clear it and keep it clear on the next visit.
    visit root_path
    assert_no_selector "[data-menu-target=dot]", visible: true
  end

  test "shows the locked state to participants" do
    Setting.lock!("The gates are sealed until the next round.")

    sign_in_as(@maker)
    assert_text "The gates are sealed"
    screenshot "09-locked"
  end

  private

  # Drags the pointer across the bottom of the hearth, where the fire actually
  # is, then clicks up in the empty sky, which the controller answers with a
  # burst of its own.
  #
  # Nothing here is asserted. Sparks only exist as characters in a <pre> that
  # the animation frame loop writes, and requestAnimationFrame is not reliably
  # scheduled in headless Firefox — it stalls for stretches of a second at a
  # time, with or without any interaction. A test that waits for a rendered
  # spark passes or fails on that stall, so this exists to put the interaction
  # in the screenshot rather than to make a claim the environment cannot keep.
  def sweep_the_hearth
    hearth = find("section.hearth")
    height = hearth.native.size.height
    # Selenium's move_to offsets are measured from the element's centre, so
    # this lands the pointer down in the fire rather than up in the wordmark.
    action = page.driver.browser.action.move_to(hearth.native, 0, (height * 0.3).to_i)

    8.times { |i| action = action.move_by(60, i.even? ? -14 : 14) }
    action.perform
    sleep 0.4

    find("section.hearth h1").click
    sleep 0.2
  end

  def screenshot(name)
    path = Rails.root.join("tmp/screenshots/#{name}.png")
    FileUtils.mkdir_p(path.dirname)
    page.save_screenshot(path)
  end
end
