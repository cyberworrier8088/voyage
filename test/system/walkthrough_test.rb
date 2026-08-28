# frozen_string_literal: true

require "application_system_test_case"

# Renders every top-level page in a real browser and screenshots each one,
# to catch what a green request-spec can't: that the page actually paints.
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
    assert_selector "h1 img.hearth__wordmark"
    screenshot "01-home"

    sweep_the_hearth
    screenshot "01-home-sparks"

    scroll_to find("section#marchlands"), align: :top
    assert_selector "section#marchlands article.parchment", text: "Aldren"
    sleep 0.3
    screenshot "01b-home-marchlands"

    page.scroll_to(0, (page.evaluate_script("window.innerHeight") * 0.82).to_i)
    sleep 0.3
    screenshot "01c-home-seam"

    sign_in_as(@maker)

    # Signing in lands on the home page, not the submissions list.
    assert_selector "h1", text: "The Marchlands"
    assert_selector ".menu-bar button[data-panel='settings']"
    assert_selector ".toast", text: "Welcome"
    screenshot "02-overview"

    find(".toast button[aria-label='Dismiss notification']").click
    assert_no_selector ".toast"

    click_through "Projects", to: "Submissions"
    screenshot "02b-submissions"

    click_through "New submission", to: "New submission"
    screenshot "03-new-submission"

    visit project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "04-submission"

    sign_in_as(@admin)
    visit admin_root_path
    assert_selector "h1", text: "Overview"
    screenshot "05-admin-overview"

    click_through "Users", to: "Users"
    screenshot "06-admin-users"

    visit edit_admin_user_path(@maker)
    assert_selector "h1", text: "Cornifer"
    screenshot "07-admin-user-edit"

    visit admin_project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "08-admin-submission"
  end

  test "the front gate announces unread patch notes, then keeps quiet" do
    Setting.current.update!(patch_notes: "Round two is open. Bring something finished.")

    # Unread patch notes open the panel automatically.
    visit root_path
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"
    screenshot "10-home-patch-notes"

    # Viewing once marks it read: no panel/dot on the next load.
    visit root_path
    assert_no_selector "[role=dialog]", visible: true
    assert_no_selector "[data-menu-target=dot]", visible: true

    find(".menu-bar button[data-panel='notes']").click
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"

    # Panels share one slot, so opening another closes this one.
    find(".menu-bar button[data-panel='settings']").click
    assert_no_selector "[role=dialog][aria-label='Patch notes']", visible: true
    assert_selector "[role=dialog][aria-label='Settings']"
    screenshot "11-home-settings"
  end

  test "walks the review panel, from the queue to a decided trail" do
    reviewer = create_user(role: :reviewer, name: "Elderbug", email: "elderbug@example.com")
    second = create_user(role: :reviewer, name: "Iselda", email: "iselda@example.com")

    @project.ship!(actor: @maker)
    @project.comment!(actor: reviewer, internal: true,
                      body: "Commit history looks thin for 11 hours. Asking before I decide.")
    @project.reject!(reviewer: reviewer,
                     reason: "The demo link 404s and the README does not say how to run it.")

    Current.actor = @admin
    @project.update!(demo_url: "https://wayward-compass.example.com/play")
    Current.actor = nil

    @project.ship!(actor: @maker)
    @project.comment!(actor: second, internal: true, body: "Demo works now. Firefox and Chrome both fine.")
    @project.comment!(actor: reviewer, internal: false, body: "Thanks for the quick turnaround.")

    sign_in_as(reviewer)

    visit review_root_path
    assert_selector "h1", text: "The queue"
    assert_text "Wayward Compass"
    screenshot "12-review-queue"

    click_through "Wayward Compass", to: "Wayward Compass"
    assert_text "shipped this"
    assert_text "rejected this"
    assert_text "shipped this again"
    # Oldest two events are behind the fold.
    find("summary", text: /show previous/i).click
    assert_text "Commit history looks thin"
    # Non-ship events (e.g. the demo link edit) are hidden until the tick is unchecked.
    assert_no_text "wayward-compass.example.com/play"
    uncheck "Hide non-ship events"
    assert_text "wayward-compass.example.com/play"
    screenshot "13-review-submission"

    # Approving without a justification is refused, keeping the half-written note.
    select "Approval", from: "review_kind"
    fill_in "review_decision[message]", with: "Approved. The incremental redraw is clever work."
    click_on "✔ Approve"
    assert_text "internal case for approving"
    assert_field "review_decision[message]", with: "Approved. The incremental redraw is clever work."
    screenshot "14-review-refused"

    fill_in "review_decision[justification]", with: "78 commits over three weeks, pace consistent " \
                                                    "with 11.5h. Demo and README check out. Nothing discounted."
    click_on "✔ Approve"
    assert_text "Approved. The participant can read your note."
    assert_text "approved this"
    screenshot "15-review-approved"

    sign_in_as(@maker)
    visit project_path(@project)
    assert_text "Approved"
    assert_text "Thanks for the quick turnaround."
    assert_no_text "Commit history looks thin"
    assert_no_text "78 commits over three weeks"
    screenshot "16-submission-history"
  end

  test "walks a newcomer through onboarding" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")

    sign_in_as(newcomer)

    # Nameplate is CSS small-caps, so match case-insensitively.
    assert_selector ".scene__name", text: /Aldren, Lord of the Marchlands/i
    assert_text "You came. Good"
    assert_no_text "who am I talking to"
    assert_no_selector "img[alt^='Portrait:']"
    screenshot "17-onboarding-scene"

    # Text types out letter by letter; wait on the `data-typing` flag rather than
    # racing the animation for a half-written string.
    assert_no_selector ".scene[data-typing]"
    assert_selector ".scene__caret", visible: true

    assert_selector "img.scene__sprite--npc[src='#{Onboarding.script.character(:aldren).portrait}']"
    assert_selector "img.scene__sprite--you[src='#{Onboarding.script.character(:you).portrait}']"

    play_the_scene
    assert_selector ".choice", count: 4
    assert_equal "An adventurer. From a long way east of here.", focused_text,
                 "the first answer should already have the keyboard"
    screenshot "17b-onboarding-answers"

    # Roving tabindex menu: arrows move within it instead of tabbing between stops.
    press :arrow_down
    press :arrow_down
    assert_equal "I forge things. Weapons, mostly.", focused_text
    press :arrow_up
    assert_equal "A sword-for-hire. The pay sounded good.", focused_text
    press :arrow_down

    press :enter
    assert_selector ".scene[data-side=you]"
    assert_text "I forge things. Weapons, mostly."
    assert_no_selector ".choice", visible: true
    screenshot "17c-onboarding-answered"

    find(".scene__lines").click
    assert_text "A maker."
    assert_selector ".scene[data-side=npc]"

    play_the_scene
    assert_selector "h1", text: "Who am I talking to?"
    assert_equal "Wizard", find("#user_character_class").value
    # No portrait picker: avatar comes from the Slack profile picture.
    assert_no_selector "img[alt^='Portrait:']"
    screenshot "17d-onboarding-character"

    # Checked via `with:` regexp, not `.value`, so this waits for the roll to land.
    click_until("⚄ Surprise me") { has_field?("Name", with: /\S/) }
    assert_selector "h1", text: "Who am I talking to?"
    screenshot "18-onboarding-rolled"

    fill_in "Name", with: "Bramwyn"
    submit_step "Next: the quest", to: "first_project"

    assert_selector ".scene__name", text: /Bramwyn/i
    assert_selector ".scene[data-side=you]"

    # Backdrop changes as the scene moves rooms during the offer.
    backdrop = find(".scene__bg")[:src]
    play_the_scene
    assert_text "Will you take it?"
    assert_no_text "prizes found nowhere else in these lands"
    assert_not_equal backdrop, find(".scene__bg")[:src],
                     "the scene should have moved rooms by the end of the brief"
    assert_selector "h1", text: "Your first quest"
    assert_no_selector "input[type=file]"
    assert_no_field "Title"
    screenshot "20-onboarding-quest"

    click_until("I'm not sure I can build anything") { has_no_button?("I'll take it", wait: 3) }
    play_to_text "none of them think yours is stupid"
    play_the_scene
    assert_selector "h1", text: "Still yours to take"
    screenshot "20b-onboarding-wavering"

    assert_equal "Bramwyn", newcomer.reload.character_name
    assert_not newcomer.onboarded?, "onboarding should not end before the last step"

    click_until("I'll take it") { has_no_button?("I'll take it", wait: 3) }
    play_to_text "walk you round the marchlands"
    play_the_scene
    assert_selector "h1", text: "The quest is yours"
    screenshot "20c-onboarding-taken"

    click_through "Let's go", to: "Your first project"
    assert newcomer.reload.onboarded?, "the closing click should finish onboarding"

    visit projects_path
    assert_selector "h1", text: "Submissions"
    screenshot "21-onboarding-done"
  end

  test "shows the locked state to participants" do
    Setting.lock!("The gates are locked until the next round.")

    sign_in_as(@maker)
    visit projects_path

    assert_text "The gates are locked"
    screenshot "09-locked"
  end

  private

  # Retries the click: headless Firefox occasionally drops a click on a
  # Turbo-driven link with no request in flight for Capybara to wait on.
  def click_through(label, to:, tries: 3, wait: 3)
    tries.times do
      click_on label, match: :first
      return if has_selector?("h1", text: to, wait: wait)
    end

    assert_selector "h1", text: to
  end

  # Same retry, but waits on the URL: the next step's heading is behind a
  # panel that won't open until the dialogue finishes.
  def submit_step(label, to:, tries: 3)
    tries.times do
      click_on label, match: :first
      return if has_current_path?(onboarding_path(step: to), wait: 3)
    rescue Capybara::ElementNotFound
      break
    end

    assert_current_path onboarding_path(step: to)
  end

  # Clicks the dialogue lines (not the box, which the sprite overlaps) until
  # the panel opens. Bounded so a scene that never opens fails clearly instead
  # of timing out at the next `fill_in`.
  def play_the_scene(limit: 24)
    play_until(limit: limit) do
      has_selector?("[data-scene-target=modal], [data-scene-target=choices]", wait: 0.4)
    end

    assert_selector "[data-scene-target=modal], [data-scene-target=choices]"
  end

  # Same as play_the_scene but stops at a specific line instead of the panel.
  def play_to_text(text, limit: 24)
    play_until(limit: limit) { has_text?(text, wait: 0.4) }

    assert_text text
  end

  def play_until(limit:)
    limit.times do
      return if yield

      find(".scene__lines").click
    end
  end

  def press(*keys) = page.driver.browser.action.send_keys(*keys).perform

  def focused_text = page.evaluate_script("document.activeElement.textContent").to_s.strip

  # Same retry as click_through, but for a click that doesn't change the page
  # (e.g. rolling a name) — the block says what to wait for instead.
  def click_until(label, tries: 3)
    tries.times do
      click_on label, match: :first
      return if yield
    end

    flunk "#{label.inspect} never took effect"
  end

  # Drags the pointer across the hearth then clicks the empty sky to trigger
  # sparks. Nothing is asserted: requestAnimationFrame stalls unreliably in
  # headless Firefox, so a spark assertion would flake on the stall rather
  # than the feature — this just puts the interaction in the screenshot.
  def sweep_the_hearth
    hearth = find("section.hearth")
    height = hearth.native.size.height
    # Selenium's move_to offsets are measured from the element's centre.
    action = page.driver.browser.action.move_to(hearth.native, 0, (height * 0.3).to_i)

    8.times { |i| action = action.move_by(60, i.even? ? -14 : 14) }
    action.perform
    sleep 0.4

    page.driver.browser.action
        .move_to(hearth.native, (hearth.native.size.width * 0.38).to_i, -(height * 0.3).to_i)
        .click
        .perform
    sleep 0.2
  end
end
