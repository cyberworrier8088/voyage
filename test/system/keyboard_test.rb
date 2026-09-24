# frozen_string_literal: true

require "application_system_test_case"

class KeyboardTest < ApplicationSystemTestCase
  test "a newcomer finishes onboarding and starts a project by keyboard alone" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")
    sign_in_as(newcomer)
    wake_the_window

    play_by_keys
    assert_selector ".choice", visible: true
    assert page.evaluate_script("document.activeElement.matches('.choice')"), "the first answer should hold focus"
    assert_focus_shown "the first answer"
    press :arrow_down
    assert page.evaluate_script("document.activeElement === document.querySelectorAll('.choice')[1]"),
           "arrow down should move to the second answer"
    assert_focus_shown "the second answer"
    activate
    play_by_keys

    # The name menu: one answer at once, a second only after a wait.
    assert_selector ".choice", count: 1, visible: true
    assert page.evaluate_script("document.activeElement.matches('.choice')"), "the only answer should hold focus"
    activate
    play_by_keys

    assert_selector ".choice", count: 3, visible: true
    assert page.evaluate_script("document.activeElement.matches('.choice')"), "the first class should hold focus"
    press :arrow_down
    press :arrow_down
    activate
    assert_selector "input[data-choice-field=user_experience_level][value=unsure]:checked", visible: :all

    # The caret taps past the reply, which submits the class form, then on through the offer to its answers.
    play_by_keys
    assert_current_path onboarding_path(step: "first_project")
    assert_selector ".choice", count: 2, visible: true
    assert page.evaluate_script("document.activeElement.matches('.choice')"), "the first answer should hold focus"
    activate
    play_by_keys if has_selector?(".scene__caret", wait: 2)
    assert_no_selector ".choice", visible: true, wait: 5
    tab_to "#user_username"
    press "bramwyn"
    tab_to "button[type=submit]"
    activate "button[type=submit]"
    assert_no_selector "#user_username", wait: 5

    play_by_keys

    assert_current_path new_project_path, ignore_query: true, wait: 10
    if has_selector?(".gate", wait: 2)
      tab_to ".gate .key--primary"
      activate ".gate .key--primary"
      assert_no_selector ".gate", wait: 5
    end
    tab_to "#project_title"
    press "Personal website"
    tab_to "#project_description"
    press "A page about me."
    tab_to "button[type=submit].key--primary"
    activate "button[type=submit].key--primary"

    assert_current_path %r{\A/projects/\d+\z}, wait: 10
    assert_selector ".tour__card", wait: 5
    assert_predicate newcomer.reload, :onboarded?
  end

  private

  def play_by_keys(limit: 24)
    limit.times do
      return if has_selector?("[data-scene-target=modal], [data-scene-target=ask], [data-scene-target=choices]", wait: 0.4)
      # A scene that submits its own form has left the page by now.
      return if has_no_selector?(".scene", wait: 0)

      assert_selector ".scene__caret", visible: true, wait: 15
      tab_to ".scene__caret"
      activate ".scene__caret"
    end

    state = page.evaluate_script(<<~JS)
      (() => {
        const scene = document.querySelector(".scene")
        const caret = document.querySelector(".scene__caret")
        return { lines: document.querySelectorAll(".scene__line").length, typing: scene?.dataset.typing,
                 caret: caret && [caret.hidden, caret.getAttribute("data-action")], active: document.activeElement.className,
                 text: document.querySelector(".scene__lines")?.textContent.trim().slice(0, 80) }
      })()
    JS
    flunk "the scene never offered choices or a panel: #{state.inspect}"
  end

  def tab_to(selector, stops: 60)
    trail = []
    stops.times do
      return if page.evaluate_script("document.activeElement.matches(arguments[0])", selector)

      press :tab
      trail << focused_description
      assert_focus_shown "a Tab stop on the way to #{selector}"
    end

    flunk "#{selector} was not reached with Tab in #{stops} stops; the trail was:\n#{trail.uniq.join("\n")}"
  end

  def press(*keys) = page.driver.browser.action.send_keys(*keys).perform

  # A headless window without OS focus does not turn Enter into a click, so
  # the focused control is activated from script there; a focused window
  # gets the real key.
  def activate(selector = nil)
    if page.evaluate_script("document.hasFocus()")
      press :enter
    else
      warn "keyboard walk: the window has no OS focus, so #{selector || 'the focused control'} is activated from script" unless @warned
      @warned = true
      page.execute_script("(arguments[0] ? document.querySelector(arguments[0]) : document.activeElement).click()", selector)
    end
  end

  def wake_the_window
    browser = page.driver.browser
    browser.switch_to.window(browser.window_handle)
    page.execute_script("window.focus()")
  end

  # A headless window without OS focus never matches :focus, so there the
  # focused element's own focus rules are read from the stylesheet instead.
  def assert_focus_shown(what)
    settle_the_screen
    shown, description = page.evaluate_script(<<~JS)
      (() => {
        const el = document.activeElement
        if (!el || el === document.body) return [true, "body"]
        const probe = document.createElement("span")
        probe.style.color = "var(--color-blue-600)"
        document.body.appendChild(probe)
        const blue = getComputedStyle(probe).color
        probe.remove()
        const name = el.tagName.toLowerCase() + (el.id ? "#" + el.id : "") + "." + [...el.classList].slice(0, 2).join(".")

        if (document.hasFocus()) {
          const cs = getComputedStyle(el)
          const outline = cs.outlineStyle !== "none" && parseFloat(cs.outlineWidth) > 0 && cs.outlineColor === blue
          const shadow = cs.boxShadow.includes(blue)
          const wrapped = el.closest("label") && getComputedStyle(el.closest("label")).boxShadow.includes(blue)
          return [Boolean(outline || shadow || wrapped), name + " (live)"]
        }

        const rules = []
        const walk = (list) => { for (const rule of list) { if (rule.cssRules) walk(rule.cssRules); if (rule.selectorText && rule.selectorText.includes(":focus")) rules.push(rule) } }
        for (const sheet of document.styleSheets) { try { walk(sheet.cssRules) } catch (e) {} }
        let ringed = false, blinded = false, blinder = ""
        for (const rule of rules) {
          for (let sel of rule.selectorText.split(",")) {
            sel = sel.trim()
            if (!sel.includes(":focus")) continue
            const bare = sel.replace(/:focus-visible|:focus-within|:focus/g, "").replace(/:not\(\)/g, "").trim()
            let hit = false
            try { hit = bare === "" || el.matches(bare) } catch (e) {}
            if (!hit) continue
            const text = rule.style.boxShadow + " " + rule.style.outline + " " + rule.style.outlineColor
            if (/shadow-focus|blue-600|0(px)? 0(px)? 0(px)? [3-9]px/.test(text)) ringed = true
            else if (/outline:\s*none|outline-style:\s*none/.test(rule.cssText) && bare !== "") { blinded = true; blinder = sel + " {" + rule.style.cssText.slice(0, 120) + "}" }
          }
        }
        return [ringed && !blinded, name + " (from stylesheet, ringed=" + ringed + " blinded by " + blinder + ")"]
      })()
    JS

    assert shown, "#{what} (#{description}) has focus but no visible ring"
  end

  def focused_description
    page.evaluate_script(<<~JS)
      (() => { const el = document.activeElement
               return el.tagName.toLowerCase() + (el.id ? "#" + el.id : "") + "." + [...el.classList].slice(0, 2).join(".") +
                      (el.closest("[hidden]") ? " (inside hidden)" : "") })()
    JS
  end
end
