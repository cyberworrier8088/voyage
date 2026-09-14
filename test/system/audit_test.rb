# frozen_string_literal: true

require "application_system_test_case"
require_relative "../page_walk"

class AuditTest < ApplicationSystemTestCase
  include PageWalk

  WIDTHS = { 375 => 812, 768 => 1024, 1280 => 900 }.freeze
  AXE = Rails.root.join("tmp/a11y/axe.min.js")
  OUT = Rails.root.join("tmp/a11y")

  setup do
    build_world
    page.driver.browser.manage.timeouts.script_timeout = 60
    skip "axe-core is not downloaded to tmp/a11y/axe.min.js" unless AXE.exist?
    FileUtils.mkdir_p(OUT.join("shots"))
  end

  test "public pages pass at every width" do
    audit(PUBLIC, "public")
  end

  test "participant pages pass at every width" do
    sign_in_as(@maker)
    audit(PARTICIPANT, "maker")
  end

  test "staff pages pass at every width" do
    sign_in_as(@admin)
    audit(STAFF, "admin")
  end

  test "the onboarding stage passes at every width" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")
    sign_in_as(newcomer)
    audit({ "onboarding-scene" => -> { onboarding_path(step: Onboarding::STEPS.first) } }, "newcomer")
  end

  private

  def audit(pages, who)
    problems = []
    widths = WIDTHS.select { |w, _| ENV["AUDIT_WIDTHS"].blank? || ENV["AUDIT_WIDTHS"].split(",").include?(w.to_s) }
    pages = pages.select { |n, _| ENV["AUDIT_PAGES"].blank? || ENV["AUDIT_PAGES"].split(",").include?(n) }

    widths.each do |width, height|
      hold_the_frame(width, height)

      pages.each do |name, path|
        forget_list_view
        label = "#{who}-#{name}@#{width}"
        report = on_frame(instance_exec(&path)) { inspect_page }
        write(label, report)
        problems.concat(judge(label, report))
      end
    end

    assert_empty problems, "#{problems.size} problems:\n#{problems.join("\n")}"
  end

  # Headless Firefox will not shrink below 500px, so pages render inside an
  # iframe sized like the device; media queries and viewport units resolve
  # against the frame.
  def hold_the_frame(width, height)
    visit rails_health_check_path
    page.execute_script(<<~JS, width, height)
      const [width, height] = arguments
      document.body.innerHTML = ""
      document.documentElement.style.cssText = "margin:0;padding:0;background:#111"
      document.body.style.cssText = "margin:0;padding:0;background:#111"
      const frame = document.createElement("iframe")
      frame.id = "frame"
      frame.style.cssText = `width:${width}px;height:${height}px;border:0;display:block`
      document.body.appendChild(frame)
    JS
    @frame = [ width, height ]
  end

  def on_frame(path)
    page.execute_script(<<~JS, path)
      const frame = document.getElementById("frame")
      frame.dataset.want = arguments[0]
      frame.src = arguments[0]
    JS
    ready = false
    120.times do
      ready = page.evaluate_script(<<~JS)
        (() => {
          const frame = document.getElementById("frame")
          const doc = frame.contentDocument
          const want = new URL(frame.dataset.want, location.origin)
          return Boolean(doc && doc.readyState !== "loading" && doc.body && doc.body.children.length > 0 &&
                         doc.location.pathname + doc.location.search === want.pathname + want.search)
        })()
      JS
      break if ready
      sleep 0.25
    end
    assert ready, "#{path} did not render inside the frame"

    within_frame("frame") do
      settle_the_screen
      yield
    end
  end

  def inspect_page
    assert_no_selector ".exception", visible: :all
    page.execute_script(File.read(AXE)) unless page.evaluate_script("typeof axe === 'object'")

    layout = page.evaluate_script(<<~JS)
      (() => {
        const width = innerWidth
        const doc = document.documentElement
        const pushed = []
        const controls = document.querySelectorAll("a[href], button, input:not([type=hidden]), select, textarea, [tabindex]:not([tabindex='-1'])")
        for (const el of controls) {
          const box = el.getBoundingClientRect()
          if (box.width === 0 && box.height === 0) continue
          if (getComputedStyle(el).visibility === "hidden") continue
          if (el.closest(".overflow-x-auto, .plate-scroll, [data-scrolls]")) continue
          if (box.right > width + 1 || box.left < -1) pushed.push(el.tagName.toLowerCase() + (el.id ? "#" + el.id : "") + (el.className ? "." + String(el.className).split(" ").slice(0, 2).join(".") : ""))
        }
        return { scrollWidth: doc.scrollWidth, width, height: doc.scrollHeight, pushed, title: document.title }
      })()
    JS

    page.execute_script(<<~JS)
      window.__axe = null
      axe.run(document, { runOnly: { type: "tag", values: ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"] } })
        .then((result) => { window.__axe = result.violations.map((v) => ({
          id: v.id, impact: v.impact, help: v.help, count: v.nodes.length,
          targets: v.nodes.slice(0, 4).map((n) => n.target.join(" ")),
          why: v.nodes.slice(0, 2).map((n) => (n.any[0] || n.all[0] || {}).message || "")
        })) })
        .catch((error) => { window.__axe = [{ id: "axe-failed", impact: "critical", help: String(error), count: 1, targets: [], why: [] }] })
    JS
    axe = nil
    120.times do
      axe = page.evaluate_script("window.__axe")
      break if axe
      sleep 0.5
    end
    axe ||= [ { "id" => "axe-timeout", "impact" => "critical", "help" => "axe did not finish in 60s", "count" => 1, "targets" => [], "why" => [] } ]

    layout.merge("violations" => axe)
  end

  def write(label, report)
    File.write(OUT.join("#{label}.json"), JSON.pretty_generate(report))
    shoot(label, report["height"])
  end

  def shoot(label, height)
    width, frame_height = @frame
    tall = [ height, (ENV["AUDIT_TALL"] || 2600).to_i ].min
    page.execute_script("document.getElementById('frame').style.height = arguments[0] + 'px'", tall)
    page.driver.browser.manage.window.resize_to([ width + 20, 1400 ].max, tall + 40)
    sleep 0.2
    page.save_screenshot(OUT.join("shots/#{label}.png"))
    page.execute_script("document.getElementById('frame').style.height = arguments[0] + 'px'", frame_height)
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  def judge(label, report)
    found = []
    found << "#{label}: scrolls sideways (#{report['scrollWidth']} > #{report['width']})" if report["scrollWidth"] > report["width"] + 1
    found << "#{label}: controls pushed out of view: #{report['pushed'].first(5).join(', ')}" if report["pushed"].any?
    report["violations"].each do |v|
      found << "#{label}: axe #{v['id']} (#{v['impact']}) x#{v['count']}: #{v['targets'].first(2).join(' | ')} :: #{v['why'].first.to_s[0, 140]}"
    end
    found
  end
end
