# frozen_string_literal: true

require "application_system_test_case"

# Every screen at the size most people will actually see it.
#
# The walkthrough runs at 1400x1100, which is a desk. This one runs at 390x844,
# which is a phone held in one hand, and it asks two questions of each screen
# that a desk never asks: does anything stick out sideways, and can you still
# reach the thing the screen is for.
#
# Sideways is the one that matters. A page that scrolls horizontally on a phone
# is not a page with a small bug in it. Every vertical swipe drifts, the fixed
# furniture in the corner sits over the wrong part of the page, and the reader
# spends the whole visit fighting the viewport. It is also the failure a
# desktop screenshot can never show you, which is why it is asserted rather
# than eyeballed.
class MobileTest < ApplicationSystemTestCase
  # Sub-pixel layout rounding puts `scrollWidth` a fraction over `innerWidth`
  # on perfectly fine pages, so a page is overflowing when it is over by
  # something a thumb could find, not by something a float could invent.
  SLOP = 2

  # Apple's minimum comfortable target, and the number every touch guideline
  # since has landed within a couple of pixels of. A control smaller than this
  # is reachable in the sense that it is on the screen, and not in the sense
  # that anyone can hit it.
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

    # Every sidebar link a real link. Two of them are locked until an act opens
    # them, and a locked link is a span, which is correct and is not what this
    # file is about: these tests measure where furniture lands on a 390px
    # screen, so they want the sidebar at its widest and busiest.
    LedgerEntry.grant!(user: @maker, kind: :shipped)
    LedgerEntry.grant!(user: @maker, kind: :approved)
  end

  test "the phone really is a phone" do
    pick_up_the_phone

    on_phone(overview_path) do
      assert_equal MobileViewport::WIDTH, page.evaluate_script("window.innerWidth"),
                   "the harness is not the width it claims, so nothing below it means anything"
      assert_equal MobileViewport::HEIGHT, page.evaluate_script("window.innerHeight")

      # And the CSS agrees, which is the part that actually decides the layout:
      # every `sm:` rule in the app is off, and the media query the stage uses
      # to decide whether there is room for two portraits is off with it.
      assert page.evaluate_script("window.matchMedia('(width < 40rem)').matches"),
             "the phone is not below Tailwind's sm breakpoint"
    end
  end

  test "the participant's screens hold their width and keep their actions in reach" do
    pick_up_the_phone

    on_phone(overview_path) do
      assert_selector "h1 img.hearth__wordmark"
      assert_holds_its_width "the front gate"
      # The one control on the front gate, and the reason anybody is here.
      assert_reachable "☞ enter ☜"
    end
    screenshot "m01-home"

    sign_in_as(@maker)
    pick_up_the_phone

    # The same address, now the home page. The sidebar is furniture pinned over
    # the map rather than laid out in the flow, which is exactly the kind of
    # thing that is fine on a desk and hanging off the side of a phone.
    on_phone(overview_path) do
      assert_selector ".overview h1", text: "The Marchlands"
      assert_holds_its_width "the overview"
      # The one act the map is offering. Cornifer has a draft, so it is that
      # draft, and the point of the assertion is that whatever it is, it is a
      # real target a thumb can hit rather than a line of prose.
      assert_reachable "Finish Wayward Compass"
      # As written, not as rendered: `assert_reachable` matches with XPath,
      # which reads the DOM, where the small-caps the sidebar is set in has not
      # happened yet.
      [ "Inventory", "Leaderboard" ].each { |name| assert_reachable name }
    end
    screenshot "m10-overview"

    on_phone(projects_path) do
      assert_selector "h1", text: "Submissions"
      assert_holds_its_width "the submissions list"
      assert_reachable "New submission"
      # The sidebar runs down the edge of the viewport on every page and the three
      # panel links sit in the far corner. On a desk both are in empty margin;
      # on a phone there is no margin, so this is where either of them would
      # land on top of the page's own furniture.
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
      # A form you cannot type into is not a form. Every field has to be both
      # on the screen and big enough to put a thumb on.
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
      # Four stat cards and two columns of panels: the densest thing in the
      # app, and the first place a fixed width would show.
      assert_holds_its_width "the admin overview"
    end
    screenshot "m05-admin-overview"

    on_phone(admin_users_path) do
      assert_selector "h1", text: "Users"
      # The one that has to be got right rather than avoided. A table cannot be
      # made narrow, so it scrolls inside its own box and the page does not,
      # which is only true if the box is really there, and this is the assertion
      # that says so.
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

  # The two pages a reviewer and a visitor spend the longest on, and the two the
  # phone sweep did not cover: one submission being read devlog by devlog, and
  # somebody's own page.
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
      # The answer to a devlog is two buttons on the row it answers, and a button you
      # cannot hit is not an answer. Scrolled to first: they are a long way
      # down a page of devlogs, which is where they belong.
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

    # The corner pill: only the name is a link now, so the name is the target,
    # and it has to be a target a thumb can find.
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
      # The stage is `height: 100dvh` with absolutely positioned art on it, so
      # it is the single most likely thing in the app to push a page sideways.
      assert_holds_its_width "the stage"

      # No room for two portraits beside a text box at this width, so there are
      # none, and the conversation is unharmed, which is the whole point of
      # them being scenery rather than content.
      assert_no_selector ".scene__sprite--npc", visible: true
      assert_text "You came. Good"

      # The text box is the control for the entire way in. Off the bottom of a
      # phone, there is no way in at all.
      assert_within_the_viewport find(".scene__lines"), "the text box"
    end
    screenshot "m08-onboarding-scene"

    on_phone(onboarding_path(step: Onboarding::STEPS.first)) do
      play_the_scene
      assert_selector ".choice", count: 4
      # Every answer is a tap target, not merely the first.
      all(".choice").each_with_index do |choice, index|
        assert_operator choice.native.size.height, :>=, TAP,
                        "answer #{index + 1} is too small to tap"
      end
      assert_holds_its_width "the answer menu"
    end
    screenshot "m09-onboarding-answers"
  end

  # The sidebar's whole bargain, and the reason the signpost is gone. There is no
  # drawer, no ☰, no breakpoint that changes the shape of anything: the column
  # a phone gets is the column a desk gets with smaller captions. So the thing
  # to prove on a 390px screen is that nothing had to be hidden to fit.
  test "the sidebar is the same sidebar on a phone, with nothing folded away" do
    sign_in_as(@maker)
    pick_up_the_phone

    on_phone(overview_path) do
      # Every destination on screen, on arrival, without opening anything. The
      # signpost could not do this: it took the first 370px of an 844px phone,
      # so it had to be shut, which meant a controller, a scrim and a ☰.
      %w[Projects Inventory Leaderboard].each do |name|
        assert_selector ".sidebar .sidebar__name", text: /#{name}/i, visible: true
      end
      assert_holds_its_width "the overview beside the sidebar"

      # The map is meant to run under the sidebar links. Nothing reserves a lane any
      # more, so that the world passes beneath the sidebar rather than starting
      # beside it. The greeting is the part that still has to clear them, and
      # a 390px screen is where it is closest to not doing so.
      assert_clear_of_the_sidebar_keys find(".overview h1"), "the greeting"
      assert_within_the_viewport find(".overview h1"), "the greeting"
    end
    screenshot "m11-sidebar"

    # Signing out lives in the settings panel, which hangs off the top right and
    # opens downward. The pill on the floor of the screen is a link to the
    # public page now, and both have to be reachable with one thumb on a 390px
    # screen rather than only on a desk.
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

  # Nothing the page draws may start inside the sidebar's lane. Measured off the
  # sidebar's own right edge rather than a number copied out of the stylesheet, so
  # this still means something after the lane is retuned.
  #
  # After the element has stopped moving, because a panel arrives on a 6px
  # slide and measuring it on the frame it becomes visible reports where it was
  # rather than where it is going to sit. Waiting on the element's own
  # animations rather than sleeping, so this neither flakes nor costs anything
  # once nothing is animating.
  def assert_clear_of_the_sidebar_keys(element, what)
    settle(element)

    lane = page.evaluate_script("document.querySelector('.sidebar__stack').getBoundingClientRect().right")
    left = page.evaluate_script("arguments[0].getBoundingClientRect().left", element)

    assert_operator left, :>=, lane,
      "#{what} starts at #{left.round}px, inside the sidebar's lane, which ends at #{lane.round}px"
  end

  # A panel 21rem wide, pinned to the right edge of a 390px phone, reaches back
  # across the sidebar's lane, and that is fine. It is a menu, and a menu is
  # allowed to cover the furniture for as long as it is open. What is not fine
  # is covering it from underneath: the sidebar and the corners share one z-index
  # band, so the only thing keeping the panel's left half touchable is DOM
  # order. Asserted by asking the browser what it would actually hand a tap,
  # rather than by reading z-indexes back out of the stylesheet.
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

  # Resolves once every animation on the element has finished. `getAnimations`
  # returns nothing at all when none are running, so this is a no-op then
  # rather than a wait.
  def settle(element)
    page.evaluate_async_script(<<~JS, element)
      const [element, done] = arguments
      Promise.all(element.getAnimations().map((a) => a.finished)).then(done, done)
    JS
  end

  # The phone itself.
  #
  # Headless Firefox will not make a window narrower than 500px. Not by
  # `resize_to` and not by `--width` at launch, and it declines silently in
  # both cases, which is worse than declining loudly: a test written against
  # either passes while quietly measuring a tablet. There is no Chrome on this
  # machine to borrow mobile emulation from.
  #
  # An iframe is a real viewport. Media queries, `dvh`, `vw` and
  # `position: fixed` inside one all resolve against the frame rather than
  # against the window, so a 390x844 frame is 390x844 as far as every line of
  # CSS in the app is concerned. Same origin, so Capybara can drive it.
  #
  # Called per test rather than in `setup`, because signing in navigates the
  # top window and throws the frame away with everything else on the page.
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

  # Points the phone at a page and runs the block inside it. Waits on a flag the
  # frame's own load event sets, because `within_frame` on its own would happily
  # start asserting against whatever document is still in there.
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
      # Inside the frame, because the page that is moving is the one in the
      # phone. `screenshot` is called from outside it, where the top document
      # has nothing to settle and would report itself still on the first ask.
      settle_the_screen
    end
  end

  # Nothing sticks out sideways. `documentElement.scrollWidth` is the width of
  # everything on the page including whatever has escaped its container, so this
  # catches a wide table, an unbroken URL and a fixed-width panel alike, without
  # having to guess in advance which one it will be.
  def assert_holds_its_width(what)
    overflow = page.evaluate_script("document.documentElement.scrollWidth - window.innerWidth")

    assert_operator overflow, :<=, SLOP,
                    "#{what} is #{overflow}px wider than the phone it is on"
  end

  # The escape hatch for content that genuinely cannot be narrowed: it takes its
  # own scrollbar and leaves the page's alone. Asserted rather than assumed,
  # because a table that overflows its box *and* the page looks identical to
  # this one until you try to scroll it.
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

  # On the screen, big enough to hit, and not tucked under the fixed sidebar links in the
  # corner. Found by its label, the way a reader finds it.
  def assert_reachable(label)
    assert_control find_button_or_link(label), label.inspect
  end

  # The same, for a link in the sidebar. Found by its caption, which is real text
  # in the link rather than an `aria-label` on it, and matched case-insensitively
  # because CSS sets it in small caps, and what a browser reports as an
  # element's text is what it renders.
  def assert_reachable_key(name)
    assert_control find(".sidebar__link", text: /#{name}/i, match: :first), name.inspect
  end

  # And for the three in the top-right corner, which carry no caption at all.
  # They are glyphs, so the label they are found by is the `aria-label`, which
  # is the same string this is asserting is reachable.
  def assert_reachable_corner_key(label)
    assert_control find(".menu-bar button[aria-label='#{label}']"), label.inspect
  end

  def assert_reachable_field(label)
    assert_control find_field(label), "the #{label} field"
  end

  # The sidebar is fixed to the left edge on every page, so the column has to
  # start after it rather than under it. The rule that reserves the lane is a
  # plain CSS one competing with a Tailwind utility on the same element, which
  # is a fight it has already lost once: this is the assertion that says it is
  # still winning.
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

  # For a control far enough down the page that the reader scrolls to it before
  # it is a question of hitting it at all.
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

  # A button here is whichever of the three shapes `Ui::ButtonComponent`
  # renders: a <button>, a link, or the button inside a `button_to` form.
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
