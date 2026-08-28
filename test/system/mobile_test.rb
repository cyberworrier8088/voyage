# frozen_string_literal: true

require "application_system_test_case"

# Runs the walkthrough's screens at 390x844 (phone) instead of 1400x1100
# (desk), asserting no horizontal overflow and that key controls are on
# screen and tappable.
class MobileTest < ApplicationSystemTestCase
  # Rounding margin: scrollWidth can exceed innerWidth by a sub-pixel amount
  # on non-overflowing pages.
  SLOP = 2

  # Apple's minimum comfortable tap target size.
  TAP = 40

  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))

    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER", verification_status: "verified",
                         ysws_eligible: true)
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER",
                         username: "cornifer")

    @project = create_project(user: @maker, title: "Wayward Compass",
                              description: "A pocket cartographer that redraws the map as you walk it.",
                              hackatime_names: %w[wayward-compass])
    @project.hackatime_links.first.update!(counted_seconds: 41_400, counted_at: Time.current)

    # Grants unlock the two sidebar links that are otherwise a span, not a
    # link, so the sidebar tested here is at its widest/busiest.
    LedgerEntry.grant!(user: @maker, kind: :shipped)
    LedgerEntry.grant!(user: @maker, kind: :approved)
  end

  test "the phone really is a phone" do
    pick_up_the_phone

    on_phone(overview_path) do
      assert_equal MobileViewport::WIDTH, page.evaluate_script("window.innerWidth"),
                   "the harness is not the width it claims, so nothing below it means anything"
      assert_equal MobileViewport::HEIGHT, page.evaluate_script("window.innerHeight")

      # Confirms Tailwind's `sm:` breakpoint is actually off at this width.
      assert page.evaluate_script("window.matchMedia('(width < 40rem)').matches"),
             "the phone is not below Tailwind's sm breakpoint"
    end
  end

  test "the participant's screens hold their width and keep their actions in reach" do
    pick_up_the_phone

    on_phone(overview_path) do
      assert_selector "h1 img.hearth__wordmark"
      assert_holds_its_width "the front gate"
      assert_reachable "☞ enter ☜"
    end
    screenshot "m01-home"

    sign_in_as(@maker)
    pick_up_the_phone

    on_phone(overview_path) do
      assert_selector ".overview h1", text: "The Marchlands"
      assert_holds_its_width "the overview"
      assert_reachable "Finish Wayward Compass"
      [ "Inventory", "Leaderboard" ].each { |name| assert_reachable name }
    end
    screenshot "m10-overview"

    on_phone(projects_path) do
      assert_selector "h1", text: "Submissions"
      assert_holds_its_width "the submissions list"
      assert_reachable "New submission"
      # On a phone there's no margin left for the fixed sidebar/corner links
      # to sit in without overlapping page content, unlike on a desk.
      assert_reachable_key "Projects"
      assert_reachable_corner_key "Settings"
    end
    screenshot "m02-submissions"

    on_phone(project_path(@project)) do
      assert_selector "h1", text: "Wayward Compass"
      assert_holds_its_width "a submission"
      assert_reachable "⚑ Ship it"
    end
    screenshot "m03-submission"

    on_phone(new_project_path) do
      assert_selector "h1", text: "New submission"
      assert_holds_its_width "the submission form"
      assert_reachable_field "Title"
      assert_reachable_field "Description"
    end
    screenshot "m04-new-submission"
  end

  test "the staff screens hold their width, tables and all" do
    @project.ship!(actor: @maker)
    sign_in_as(@admin)
    pick_up_the_phone

    on_phone(admin_root_path) do
      assert_selector "h1", text: "Overview"
      assert_holds_its_width "the admin overview"
    end
    screenshot "m05-admin-overview"

    on_phone(admin_users_path) do
      assert_selector "h1", text: "Users"
      # A table can't be made narrow, so it must scroll inside its own box
      # instead of the page.
      assert_holds_its_width "the user table"
      assert_scrolls_inside_itself "table"
    end
    screenshot "m06-admin-users"

    on_phone(review_root_path) do
      assert_selector "h1", text: "The queue"
      assert_holds_its_width "the review queue"
      assert_scrolls_inside_itself "table"
    end
    screenshot "m07-review-queue"
  end

  test "a submission under review and a profile hold their width" do
    @maker.update!(character_name: "Cornifer", tagline: "Mapping the parts nobody walks twice.",
                   bio: "I draw maps of places that keep moving.")
    @project.ship!(actor: @maker)
    create_devlog(@project)
    ProfileComment.create!(user: @maker, author: @admin, body: "The weather shader is very good.")
    sign_in_as(@admin)
    pick_up_the_phone

    on_phone(review_project_path(@project)) do
      assert_selector "h1", text: "Wayward Compass"
      assert_holds_its_width "a submission under review"
      assert_clear_of_the_sidebar "the review page"
      # Scrolled to first: these buttons sit far down a page of devlogs.
      assert_reachable_once_scrolled_to ".devlog-answer button[value=approve]", "the devlog tick"
      assert_reachable_once_scrolled_to ".devlog-answer button[value=reject]", "the devlog cross"
    end
    screenshot "m11-review-submission"

    on_phone(profile_path(@maker.username)) do
      assert_selector "h1", text: "Cornifer"
      assert_holds_its_width "a profile"
      assert_clear_of_the_sidebar "a profile"
      assert_selector "#comments"
    end
    screenshot "m12-profile"

    on_phone(overview_path) do
      assert_control find(".account__who"), "the account pill link"
    end
  end

  test "the stage plays on a phone" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")
    sign_in_as(newcomer)
    pick_up_the_phone

    on_phone(onboarding_path(step: Onboarding::STEPS.first)) do
      assert_selector ".scene__name", text: /Aldren/i
      assert_holds_its_width "the stage"

      # No room for two portraits beside the text box at this width; they're
      # scenery, so dropping them doesn't harm the conversation.
      assert_no_selector ".scene__sprite--npc", visible: true
      assert_text "You came. Good"

      assert_within_the_viewport find(".scene__lines"), "the text box"
    end
    screenshot "m08-onboarding-scene"

    on_phone(onboarding_path(step: Onboarding::STEPS.first)) do
      play_the_scene
      assert_selector ".choice", count: 4
      all(".choice").each_with_index do |choice, index|
        assert_operator choice.native.size.height, :>=, TAP,
                        "answer #{index + 1} is too small to tap"
      end
      assert_holds_its_width "the answer menu"
    end
    screenshot "m09-onboarding-answers"
  end

  # No drawer, no breakpoint: the sidebar is the same column on phone and
  # desk, just with smaller captions, so nothing needs to be hidden to fit.
  test "the sidebar is the same sidebar on a phone, with nothing folded away" do
    sign_in_as(@maker)
    pick_up_the_phone

    on_phone(overview_path) do
      %w[Projects Inventory Leaderboard].each do |name|
        assert_selector ".sidebar .sidebar__name", text: /#{name}/i, visible: true
      end
      assert_holds_its_width "the overview beside the sidebar"

      # Page content runs under the sidebar links (no reserved lane), but the
      # greeting text still has to clear them.
      assert_clear_of_the_sidebar_keys find(".overview h1"), "the greeting"
      assert_within_the_viewport find(".overview h1"), "the greeting"
    end
    screenshot "m11-sidebar"

    on_phone(overview_path) do
      assert_selector ".account a[href='/u/#{@maker.username}'] img.account__portrait"

      find(".menu-bar button[aria-label='Settings']").click

      panel = find("[data-panel='settings'][role=dialog]", visible: true)
      assert_within_the_viewport panel, "the settings panel"
      assert_over_the_sidebar_keys panel, "the settings panel"
      assert_selector ".account button", text: "Sign out", visible: true
      assert_holds_its_width "the settings panel open"
    end
    screenshot "m12-account"
  end

  private

  # Measures off the sidebar's live right edge, not a hardcoded value, so
  # content may not start inside its lane. Waits for animations to settle
  # first so a sliding panel isn't measured mid-slide.
  def assert_clear_of_the_sidebar_keys(element, what)
    settle(element)

    lane = page.evaluate_script("document.querySelector('.sidebar__stack').getBoundingClientRect().right")
    left = page.evaluate_script("arguments[0].getBoundingClientRect().left", element)

    assert_operator left, :>=, lane,
      "#{what} starts at #{left.round}px, inside the sidebar's lane, which ends at #{lane.round}px"
  end

  # The panel and sidebar share one z-index band, so DOM order alone decides
  # which is on top. Asks the browser what a tap at that point would actually
  # hit, rather than reading z-indexes back out of the stylesheet.
  def assert_over_the_sidebar_keys(element, what)
    settle(element)

    on_top = page.evaluate_script(<<~JS, element)
      (function (el) {
        const box = el.getBoundingClientRect()
        return el.contains(document.elementFromPoint(box.left + 4, box.top + box.height / 2))
      })(arguments[0])
    JS

    assert on_top, "#{what} is painted under the sidebar, so its left edge cannot be touched"
  end

  # Resolves once every animation on the element has finished (no-op if none
  # are running).
  def settle(element)
    page.evaluate_async_script(<<~JS, element)
      const [element, done] = arguments
      Promise.all(element.getAnimations().map((a) => a.finished)).then(done, done)
    JS
  end

  # Headless Firefox silently refuses to resize its window below 500px (no
  # Chrome mobile emulation available here either), so an iframe is used as
  # the real 390x844 viewport instead — media queries and `dvh`/`vw`/`fixed`
  # all resolve against the frame. Called per test, not in `setup`, because
  # signing in navigates the top window and discards the frame.
  def pick_up_the_phone
    visit root_path

    page.execute_script(<<~JS, MobileViewport::WIDTH, MobileViewport::HEIGHT)
      const [width, height] = arguments
      document.body.innerHTML = ""
      document.documentElement.style.cssText = "margin:0;padding:0;background:#000"
      document.body.style.cssText = "margin:0;padding:0;background:#000"

      const phone = document.createElement("iframe")
      phone.id = "phone"
      phone.style.cssText = `width:${width}px;height:${height}px;border:0;display:block`
      document.body.appendChild(phone)
    JS
  end

  # Waits on a flag set by the frame's own load event, since `within_frame`
  # alone would assert against whatever document happens to still be there.
  def on_phone(path, &block)
    page.execute_script(<<~JS, path)
      const phone = document.getElementById("phone")
      delete phone.dataset.ready
      phone.addEventListener("load", () => { phone.dataset.ready = "1" }, { once: true })
      phone.src = arguments[0]
    JS

    assert_selector "#phone[data-ready='1']", visible: :all

    within_frame("phone") do
      block.call
      # Called inside the frame: the top document has nothing to settle and
      # would falsely report itself already still.
      settle_the_screen
    end
  end

  # `scrollWidth` includes anything that has escaped its container, so this
  # catches any overflow source (wide table, unbroken URL, fixed-width panel)
  # without needing to guess which.
  def assert_holds_its_width(what)
    overflow = page.evaluate_script("document.documentElement.scrollWidth - window.innerWidth")

    assert_operator overflow, :<=, SLOP,
                    "#{what} is #{overflow}px wider than the phone it is on"
  end

  # Asserted rather than assumed: a table overflowing its box *and* the page
  # looks identical to this case until you actually try to scroll it.
  def assert_scrolls_inside_itself(selector)
    contained = page.evaluate_script(<<~JS, find(selector, match: :first))
      (function (el) {
        const box = el.parentElement
        return el.scrollWidth > box.clientWidth &&
               getComputedStyle(box).overflowX !== "visible"
      })(arguments[0])
    JS

    assert contained, "#{selector} does not scroll inside its own box"
  end

  def assert_reachable(label)
    assert_control find_button_or_link(label), label.inspect
  end

  # Matched case-insensitively: CSS renders the sidebar caption in small
  # caps, but the DOM text is mixed case.
  def assert_reachable_key(name)
    assert_control find(".sidebar__link", text: /#{name}/i, match: :first), name.inspect
  end

  # The three corner controls are glyphs with no caption, so they're found
  # by aria-label instead.
  def assert_reachable_corner_key(label)
    assert_control find(".menu-bar button[aria-label='#{label}']"), label.inspect
  end

  def assert_reachable_field(label)
    assert_control find_field(label), "the #{label} field"
  end

  # The lane-reserving rule is a plain CSS rule competing with a Tailwind
  # utility on the same element; this asserts it's still winning that fight.
  def assert_clear_of_the_sidebar(what)
    gap = page.evaluate_script(<<~JS)
      (function () {
        const column = document.querySelector(".page-column")
        const stack = document.querySelector(".sidebar__stack")
        if (!column || !stack) return null
        const text = column.firstElementChild || column
        return text.getBoundingClientRect().left - stack.getBoundingClientRect().right
      })()
    JS

    refute_nil gap, "#{what} has no column or no sidebar to measure"
    assert_operator gap, :>=, 0,
                    "#{what} starts #{gap.abs.round}px underneath the sidebar links"
  end

  def assert_reachable_once_scrolled_to(selector, what)
    control = find(selector)
    page.scroll_to(control, align: :center)
    assert_control control, what
  end

  def assert_control(control, what)
    assert control.visible?, "#{what} is not on the screen"
    assert_operator control.native.size.height, :>=, TAP, "#{what} is too small to tap"
    assert_within_the_viewport control, what
  end

  def assert_within_the_viewport(element, what)
    box = page.evaluate_script(<<~JS, element)
      (function (el) {
        const r = el.getBoundingClientRect()
        return { left: r.left, right: r.right, top: r.top, bottom: r.bottom,
                 width: window.innerWidth, height: window.innerHeight }
      })(arguments[0])
    JS

    assert_operator box["left"], :>=, -SLOP, "#{what} runs off the left of the screen"
    assert_operator box["right"], :<=, box["width"] + SLOP, "#{what} runs off the right of the screen"
    assert_operator box["bottom"], :>, 0, "#{what} is above the top of the screen"
    assert_operator box["top"], :<, box["height"], "#{what} is below the bottom of the screen"
  end

  # Matches whichever of the three shapes `Ui::ButtonComponent` renders: a
  # <button>, a link, or the button inside a `button_to` form.
  def find_button_or_link(label)
    find(:xpath, ".//button[contains(., #{label.inspect})] | .//a[contains(., #{label.inspect})]",
         match: :first)
  end

  def play_the_scene(limit: 24)
    limit.times do
      break if has_selector?("[data-scene-target=modal], [data-scene-target=choices]", wait: 0.4)

      find(".scene__lines").click
    end

    assert_selector "[data-scene-target=modal], [data-scene-target=choices]"
  end
end
