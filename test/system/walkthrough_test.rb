# frozen_string_literal: true

require "application_system_test_case"

# Renders every top-level page in a real browser and saves a screenshot of
# each. This is the evidence that the app boots and the design system actually
# paints. A green request-spec proves the ERB parsed, not that anyone can look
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
    assert_selector "h1 img.hearth__wordmark"
    screenshot "01-home"

    sweep_the_hearth
    screenshot "01-home-sparks"

    # The map has no affordance to click; you just keep scrolling and the fire
    # dissolves into it, so the walkthrough scrolls the way a visitor would.
    scroll_to find("section#marchlands"), align: :top
    assert_selector "section#marchlands article.parchment", text: "Aldren"
    sleep 0.3
    screenshot "01b-home-marchlands"

    # Halfway down: the seam, where the ASCII and the map are both on screen.
    page.scroll_to(0, (page.evaluate_script("window.innerHeight") * 0.82).to_i)
    sleep 0.3
    screenshot "01c-home-seam"

    sign_in_as(@maker)

    # Signing in lands on the overworld, not on the filing cabinet: coming back
    # to a game puts you on the map.
    assert_selector "h1", text: "The Marchlands"
    # The keys came in with the visitor, and the sign-in notice arrives as a
    # toast in the corner rather than as a band pushed into the page.
    assert_selector ".menu-bar button[data-panel='settings']"
    assert_selector ".toast", text: "Welcome"
    screenshot "02-overview"

    # Dismissed here rather than after the next step: the notice is a flash, so
    # it is spent by the first navigation and there would be nothing left to
    # click on the far side of one.
    find(".toast button[aria-label='Dismiss notification']").click
    assert_no_selector ".toast"

    # And the cabinet is one step from the map, off the rail.
    click_through "Submissions", to: "Submissions"
    screenshot "02b-submissions"

    click_through "New submission", to: "New submission"
    screenshot "03-new-submission"

    visit project_path(@project)
    assert_selector "h1", text: "Wayward Compass"
    screenshot "04-submission"

    # Same browser, admin session.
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

    # Unread on this browser, so the panel opens itself rather than waiting to
    # be found behind a glyph.
    visit root_path
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"
    screenshot "10-home-patch-notes"

    # Shown once counts as read: no panel and no dot on the next page load,
    # otherwise every navigation would reopen it.
    visit root_path
    assert_no_selector "[role=dialog]", visible: true
    assert_no_selector "[data-menu-target=dot]", visible: true

    find(".menu-bar button[data-panel='notes']").click
    assert_selector "[role=dialog][aria-label='Patch notes']", text: "Round two is open"

    # Opening another key has to put the first one away, because they share the
    # one position under the corner they hang off.
    find(".menu-bar button[data-panel='settings']").click
    assert_no_selector "[role=dialog][aria-label='Patch notes']", visible: true
    assert_selector "[role=dialog][aria-label='Settings']"
    screenshot "11-home-settings"
  end

  test "walks the review panel, from the queue to a decided trail" do
    reviewer = create_user(role: :reviewer, name: "Elderbug", email: "elderbug@example.com")
    second = create_user(role: :reviewer, name: "Iselda", email: "iselda@example.com")

    # The example sequence from the brief, built through the real methods: ship,
    # internal note, rejection, a super admin's correction, reship, two more
    # comments, approval.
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
    # The whole trail, in order, internal notes included: this is the reviewers' room.
    assert_text "shipped this"
    assert_text "sent this back"
    assert_text "shipped this again"
    assert_text "Commit history looks thin"
    assert_text "wayward-compass.example.com/play"
    screenshot "13-review-submission"

    # Approving without the internal justification is refused, and refused
    # with the half-written note still in the box.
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

    # And the participant's half of the same trail: their ships, the forwarded
    # comment and the verdict, with none of the reviewers' workings.
    sign_in_as(@maker)
    visit project_path(@project)
    assert_text "Approved"
    assert_text "Thanks for the quick turnaround."
    assert_no_text "Commit history looks thin"
    assert_no_text "78 commits over three weeks"
    screenshot "16-submission-history"
  end

  # The integration tests already prove the gate holds and the validations bite.
  # This exists for the two things only a browser can answer: that the
  # placeholder portraits actually paint, and that a newcomer can get from the
  # callback to their first submission without ever being told what to do.
  test "walks a newcomer through the way in" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")

    sign_in_as(newcomer)

    # No navigating to it: signing in for the first time lands on the stage.
    # The nameplate is set in small caps by the stylesheet, so it is matched
    # case-insensitively rather than against what the CSS made of it.
    assert_selector ".scene__name", text: /Aldren, Lord of the Marchlands/i
    # One beat at a time. The first line is up and the last one is not, and the
    # panel with the form in it is not open yet either.
    assert_text "You came. Good"
    assert_no_text "who am I talking to"
    assert_no_selector "img[alt^='Portrait:']"
    screenshot "17-onboarding-scene"

    # And it arrives a letter at a time rather than all at once. Asserted
    # through the flag the box wears while a line is still coming, not by
    # racing the animation for a half-written string: the flag is up at some
    # point and down once the line has landed, and both of those are true
    # however fast the machine running this is.
    assert_no_selector ".scene[data-typing]"
    assert_selector ".scene__caret", visible: true

    # Both speakers are on the stage as framed busts, his on the left and yours
    # on the right, and the lit one is whoever is talking.
    assert_selector "img.scene__sprite--npc[src='#{Onboarding.script.character(:aldren).portrait}']"
    assert_selector "img.scene__sprite--you[src='#{Onboarding.script.character(:you).portrait}']"

    # Clicking the box is the control. When he asks a question the scene has
    # answers for, the answers come up on your side of the room.
    play_the_scene
    assert_selector ".choice", count: 4
    assert_equal "An adventurer. From a long way east of here.", focused_text,
                 "the first answer should already have the keyboard"
    screenshot "17b-onboarding-answers"

    # A roving tabindex: the arrows move within the menu rather than tab
    # stepping through four separate stops. Sent to whatever has focus, because
    # that is the element the handler is on.
    press :arrow_down
    press :arrow_down
    assert_equal "I forge things. Weapons, mostly.", focused_text
    press :arrow_up
    assert_equal "A sword-for-hire. The pay sounded good.", focused_text
    press :arrow_down

    # Answering switches the scene to your side and puts the words in your
    # mouth, and he has something to say back to each one.
    press :enter
    assert_selector ".scene[data-side=you]"
    assert_text "I forge things. Weapons, mostly."
    assert_no_selector ".choice", visible: true
    screenshot "17c-onboarding-answered"

    find(".scene__lines").click
    assert_text "A maker."
    assert_selector ".scene[data-side=npc]"

    # And the panel opens with the class that answer implied already filled
    # in, still a select, still yours to change.
    play_the_scene
    assert_selector "h1", text: "Who am I talking to?"
    assert_equal "Wizard", find("#user_character_class").value
    # A name and a class, and no face to pick: it is the Slack profile picture
    # now, fetched by the bot rather than chosen off a grid.
    assert_no_selector "img[alt^='Portrait:']"
    screenshot "17d-onboarding-character"

    # The escape hatch, which is the whole reason this step is allowed to exist:
    # one click fills it in and nothing is lost. Checked with a `with:` regexp
    # rather than by reading `.value`, because the matcher waits for the roll to
    # come back and reading the attribute does not.
    click_until("⚄ Roll the bones") { has_field?("Name", with: /\S/) }
    # And coming back to a step you have already answered does not replay four
    # lines you have read: the panel is open on arrival.
    assert_selector "h1", text: "Who am I talking to?"
    screenshot "18-onboarding-rolled"

    fill_in "Name", with: "Bramwyn"
    submit_step "Next: what you are good at", to: "abilities"

    # Answering switched the scene over: the nameplate wears the name that was
    # not there a moment ago, and the first beat of this step is your own line
    # from the last one.
    assert_selector ".scene__name", text: /Bramwyn/i
    assert_selector ".scene[data-side=you]"

    play_the_scene
    assert_selector "h1", text: "What are you good at?"

    # The point-buy, which is the only part of the way in with any JavaScript
    # behind it, so this is the only place the counter and the keys are
    # exercised at all.
    assert_selector "[data-points-target=remaining]", text: "6"
    assert_button "Next: the quest", disabled: true

    # The keys are found by aria-label, the way the glyph keys are: Capybara's
    # button locator does not read aria-label unless told to.
    #
    # The floor holds: everything starts at 1 and cannot go lower.
    assert_selector "button[aria-label='Lower Might'][disabled]"

    4.times { find("button[aria-label='Raise Might']").click }
    assert_selector "[data-points-target=remaining]", text: "2"
    # Might is at the ceiling now, so its own key goes quiet while the others
    # stay live.
    assert_selector "button[aria-label='Raise Might'][disabled]"
    assert_no_selector "button[aria-label='Raise Craft'][disabled]"

    find("button[aria-label='Raise Craft']").click
    find("button[aria-label='Raise Wits']").click
    assert_selector "[data-points-target=remaining]", text: "0"
    # Nothing left to give, so every key up goes quiet and the door opens.
    assert_selector "button[aria-label='Raise Spirit'][disabled]"
    assert_button "Next: the quest", disabled: false
    screenshot "19-onboarding-abilities"

    submit_step "Next: the quest", to: "first_project"

    # The last step is the brief, and it walks: the backdrop changes under him
    # as he moves from the workbench to the hours to what it pays.
    backdrop = find(".scene__bg")[:src]
    play_the_scene
    # The last thing he says before the panel: one line, and the rest of the
    # brief already read and gone.
    assert_text "What will you build?"
    assert_no_text "prizes found nowhere else in these lands"
    assert_not_equal backdrop, find(".scene__bg")[:src],
                     "the scene should have moved rooms by the end of the brief"
    assert_selector "h1", text: "Take the quest"
    screenshot "20-onboarding-quest"

    # Answered on the stage, in the scene's own panel, and with nothing asked
    # for that a newcomer cannot have yet.
    assert_no_selector "input[type=file]"
    fill_in "Title", with: "Lantern"
    fill_in "Description", with: "A tiny lamp that follows your cursor across the page."
    fill_in "Demo URL", with: "https://lantern.example.com"
    screenshot "20b-onboarding-quest-form"

    # Never leaves the step, and comes back on a line nobody has clicked
    # through yet, so the landmark is the form going away rather than any text.
    click_until("Take the quest") { has_no_button?("Take the quest", wait: 3) }

    # And he has read it: the project by name, and a remark on what was
    # actually filled in rather than a receipt that would fit anything. A beat
    # or two in, because the recap of the earlier steps is said first.
    play_to_text "Noted, and on the list"
    assert_text "watch it run"

    play_the_scene
    assert_selector "h1", text: "Lantern"
    screenshot "20c-onboarding-reply"

    assert_equal "Bramwyn", newcomer.reload.character_name
    assert_not newcomer.onboarded?, "the way in should not end before the door"

    click_through "Into the keep", to: "Lantern"
    assert newcomer.reload.onboarded?, "the closing click should finish the way in"
    assert_predicate newcomer.projects.sole, :draft?

    # And the rest of the app opens up, which it did not a moment ago.
    visit projects_path
    assert_selector "h1", text: "Submissions"
    screenshot "21-onboarding-done"
  end

  # Where the notice lives is the submissions list and the front gate. Sign-in
  # lands on the overworld now, which does not carry it, so this walks to it
  # rather than asserting on arrival, which is what it used to be able to do.
  test "shows the locked state to participants" do
    Setting.lock!("The gates are sealed until the next round.")

    sign_in_as(@maker)
    visit projects_path

    assert_text "The gates are sealed"
    screenshot "09-locked"
  end

  private

  # Follows a link and waits for the page it leads to.
  #
  # Headless Firefox drops the occasional click on a Turbo-driven link: the
  # element takes focus, the visit never starts, and the test sits on the page
  # it was already on. Capybara's waiting cannot rescue that, because there is
  # no request in flight to wait for. So click, check, and click once more
  # before believing the page is genuinely wrong.
  def click_through(label, to:, tries: 3, wait: 3)
    tries.times do
      click_on label, match: :first
      return if has_selector?("h1", text: to, wait: wait)
    end

    assert_selector "h1", text: to
  end

  # The same guard again, for the way in, where the landmark has to be the URL.
  # A step opens on a line you have already read and its heading is inside a
  # panel that will not open until Aldren has finished talking, so there is no
  # text on the far side of the click worth waiting for.
  def submit_step(label, to:, tries: 3)
    tries.times do
      click_on label, match: :first
      return if has_current_path?(onboarding_path(step: to), wait: 3)
    rescue Capybara::ElementNotFound
      break
    end

    assert_current_path onboarding_path(step: to)
  end

  # Clicks the text box until the scene has said everything it has to say and
  # the panel opens. Clicks the lines rather than the box itself: the sprite
  # stands in front of the box's left end, and the padding that keeps the words
  # clear of him keeps this click clear of him too.
  #
  # Bounded, so a scene that never opens fails as a scene rather than as a
  # timeout at the next `fill_in`. Two clicks a line rather than one, because
  # the lines type themselves out and the first click on a line that is still
  # arriving lands it rather than skipping it, so the ceiling is twice the
  # longest scene plus room to spare.
  def play_the_scene(limit: 24)
    play_until(limit: limit) do
      has_selector?("[data-scene-target=modal], [data-scene-target=choices]", wait: 0.4)
    end

    assert_selector "[data-scene-target=modal], [data-scene-target=choices]"
  end

  # The same, stopping at a line rather than at the panel. A scene only ever
  # shows one line at a time, so a beat in the middle of one has to be caught
  # on its way past.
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

  # Sent at whatever has focus rather than at an element, because the answer
  # menu moves focus as you arrow through it and the handler is on the option
  # that has it.
  def press(*keys) = page.driver.browser.action.send_keys(*keys).perform

  def focused_text = page.evaluate_script("document.activeElement.textContent").to_s.strip

  # The same guard for a click that leaves the heading alone. Rolling a step
  # puts you back on the step you were already on, so there is no new page to
  # wait for and the block says what to wait for instead.
  def click_until(label, tries: 3)
    tries.times do
      click_on label, match: :first
      return if yield
    end

    flunk "#{label.inspect} never took effect"
  end

  # Drags the pointer across the bottom of the hearth, where the fire actually
  # is, then clicks up in the empty sky, which the controller answers with a
  # burst of its own.
  #
  # Nothing here is asserted. Sparks only exist as characters in a <pre> that
  # the animation frame loop writes, and requestAnimationFrame is not reliably
  # scheduled in headless Firefox. It stalls for stretches of a second at a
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

    # A click is answered wherever it lands except on the wordmark and the
    # controls, which the controller keeps quiet, so this aims at the empty sky
    # off to one side of the panel rather than at the h1.
    page.driver.browser.action
        .move_to(hearth.native, (hearth.native.size.width * 0.38).to_i, -(height * 0.3).to_i)
        .click
        .perform
    sleep 0.2
  end
end
