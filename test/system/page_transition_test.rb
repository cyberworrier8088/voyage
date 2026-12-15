# frozen_string_literal: true

require "application_system_test_case"

class PageTransitionTest < ApplicationSystemTestCase
  ROWS = Ui::CurtainComponent::ROWS
  CLOSED_ROW = "matrix(1, 0, 0, 1, 0, 0)"

  # Headless Firefox delivers transitionend in irregular batches, so this records where the rows
  # start the lift and whether the lift transition runs, not when it ends.
  # Listeners sit on window so they survive Turbo's body swap.
  RECORD = <<~JS
    window.resetCurtainLog = () => { window.curtainLog = { liftFrom: null, previewAtLift: null, liftRuns: 0, renders: [], closes: 0 } }
    document.addEventListener("turbo:render", () => window.curtainLog.renders.push(document.documentElement.hasAttribute("data-turbo-preview") ? "preview" : "page"))
    window.resetCurtainLog()
    const html = document.documentElement
    const lifting = () => html.classList.contains("keep-curtained-lifting")
    new MutationObserver(() => {
      if (html.classList.contains("keep-curtained")) window.curtainLog.closes += 1
      if (lifting() && !window.curtainLog.liftFrom) {
        window.curtainLog.liftFrom = [ ...document.querySelectorAll(".curtain__row") ].map((row) => getComputedStyle(row).transform)
        window.curtainLog.previewAtLift = html.hasAttribute("data-turbo-preview")
      }
    }).observe(html, { attributes: true, attributeFilter: [ "class" ] })
    window.addEventListener("transitionrun", (event) => {
      if (lifting() && event.target.matches?.(".curtain__row")) window.curtainLog.liftRuns += 1
    }, true)
  JS

  setup do
    visit root_path
    assert_selector ".curtain", visible: :all
    page.execute_script(RECORD)
  end

  test "a page visit covers the whole screen before the rows lift" do
    log = transition_to(college_path, "page-transition")

    assert_equal [ CLOSED_ROW ] * ROWS, log["liftFrom"]
    assert_equal ROWS, log["liftRuns"]
  end

  test "a revisit lifts the rows over the fetched page, not the cached preview" do
    transition_to(college_path, "page-transition-first-visit")
    # Turbo drops the cached preview when the response arrives within a frame, as it does from a local server.
    page.execute_script(<<~JS)
      const fetchNow = window.fetch
      window.fetch = (...args) => new Promise((resolve) => setTimeout(resolve, 800)).then(() => fetchNow(...args))
    JS
    log = transition_to(root_path, "page-transition-revisit")

    assert_equal [ "preview", "page" ], log["renders"]
    assert_equal false, log["previewAtLift"]
    assert_equal [ CLOSED_ROW ] * ROWS, log["liftFrom"]
    assert_equal ROWS, log["liftRuns"]
  end

  test "a visit from one shop page to another skips the curtain" do
    transition_to(shop_path, "page-transition-into-shop")
    log = plain_visit_to(shop_path(sort: "price"), "page-transition-within-shop")

    assert_equal 0, log["closes"]
    assert_equal [ "page" ], log["renders"]
  end

  test "reduced animation skips the curtain" do
    page.execute_script(<<~JS)
      localStorage.setItem("keep:reduced-animation", "on")
      window.dispatchEvent(new CustomEvent("keep:settings-changed"))
    JS
    log = plain_visit_to(college_path, "page-transition-reduced-animation")

    assert_equal 0, log["closes"]
    assert_equal [ "page" ], log["renders"]
  end

  private

  def plain_visit_to(path, label)
    page.execute_script("window.resetCurtainLog()")
    page.execute_script("Turbo.visit(#{path.to_json})")
    assert_current_path path

    deadline = 3.seconds.from_now
    log = page.evaluate_script("window.curtainLog")
    while log["renders"].empty? && Time.current < deadline
      sleep 0.05
      log = page.evaluate_script("window.curtainLog")
    end
    screenshot(label)
    log
  end

  def transition_to(path, label)
    page.execute_script("window.resetCurtainLog()")
    page.execute_script("Turbo.visit(#{path.to_json})")
    assert_current_path path

    deadline = 3.seconds.from_now
    log = page.evaluate_script("window.curtainLog")
    while (log["liftRuns"] < ROWS || page.evaluate_script("document.documentElement.className").present?) && Time.current < deadline
      sleep 0.05
      log = page.evaluate_script("window.curtainLog")
    end

    artifact = Rails.root.join("tmp/screenshots/#{label}.json")
    FileUtils.mkdir_p(artifact.dirname)
    File.write(artifact, JSON.pretty_generate(log))
    log
  end
end
