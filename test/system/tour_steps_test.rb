# frozen_string_literal: true

require "application_system_test_case"

class TourStepsTest < ApplicationSystemTestCase
  test "the home walk keeps its card clear of each target" do
    maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                           slack_id: "U0MAPMAKER", tour_seen_at: nil)
    create_project(user: maker)
    create_published_campaign
    sign_in_as(maker)
    visit overview_path

    walk("home", Ui::TourComponent::HOME_STEPS.size)
  end

  test "the devlog walk keeps its card clear of the updates" do
    maker = create_veteran(name: "Cornifer", email: "cornifer@example.com",
                           slack_id: "U0MAPMAKER", tour_seen_at: 1.day.ago, devlog_tour_seen_at: nil)
    project = create_project(user: maker)
    sign_in_as(maker)
    visit project_path(project)

    assert_selector ".tour__card", text: Ui::TourComponent::DEVLOG_STEPS.first[:title]
    walk("devlog", Ui::TourComponent::DEVLOG_STEPS.size)
  end

  private

  def walk(name, count)
    count.times do |index|
      assert_selector ".tour__card", text: "#{index + 1} of #{count}"
      settle_the_screen
      check_placement("#{name} step #{index + 1}")
      screenshot "tour-#{name}-#{index + 1}"

      if index + 1 < count
        before = page.evaluate_script("window.scrollY")
        page.scroll_to(0, before + 120)
        settle_the_screen
        check_placement("#{name} step #{index + 1} after a scroll")
        assert_pinned("#{name} step #{index + 1}")
        advance
      end
    end
  end

  def assert_pinned(label)
    locked, overflow, fits = page.evaluate_script(<<~JS)
      (() => {
        const html = document.documentElement
        const tour = document.querySelector(".tour")
        const step = window.Stimulus.getControllerForElementAndIdentifier(tour, "tour").steps.at(-1)
        const node = document.querySelector(".tour__ring")
        return [html.classList.contains("tour-locked"), getComputedStyle(html).overflow,
                node.hidden || node.getBoundingClientRect().height <= innerHeight]
      })()
    JS

    assert_equal fits, locked, "#{label}: the pin does not match whether the target fits"
    assert_equal "hidden", overflow, "#{label}: wheel scrolling is not blocked" if locked
  end

  def advance
    page.execute_script(<<~JS)
      const tour = document.querySelector(".tour")
      window.Stimulus.getControllerForElementAndIdentifier(tour, "tour").move(1)
    JS
  end

  def check_placement(label)
    report = nil
    50.times do
      report = placement
      break if report["ringOff"] < 2
      sleep 0.1
    end

    assert report["inView"], "#{label}: the card left the viewport (#{report['target']})"
    assert_equal 0, report["hits"], "#{label}: the card covers what it points at (#{report['target']})"
    assert report["ringOff"] < 2, "#{label}: the ring drifted from its target (#{report['target']})"
  end

  def placement
    page.evaluate_script(<<~JS)
      (() => {
        const tour = document.querySelector(".tour")
        const controller = window.Stimulus.getControllerForElementAndIdentifier(tour, "tour")
        const step = controller.steps[controller.index]
        const card = document.querySelector(".tour__card").getBoundingClientRect()
        const nodes = (step.require || []).map((s) => document.querySelector(s)).filter(Boolean)
        if (!nodes.length && step.node) nodes.push(step.node)
        const docked = matchMedia("(width < 48rem) or (height < 40rem)").matches
        const hits = nodes.filter((node) => {
          const b = node.getBoundingClientRect()
          if (docked && b.height + 16 > card.top) return false
          return card.left < b.right && card.right > b.left && card.top < b.bottom && card.bottom > b.top
        }).length
        const ring = document.querySelector(".tour__ring").getBoundingClientRect()
        const target = step.node ? step.node.getBoundingClientRect() : null
        const ringOff = target ? Math.abs(ring.top + 8 - target.top) + Math.abs(ring.left + 8 - target.left) : 0
        const bar = document.querySelector(".dock")?.getBoundingClientRect()
        const floor = bar && bar.bottom >= innerHeight - 1 && bar.top > innerHeight / 2 ? bar.top : innerHeight
        return { hits, ringOff, inView: card.top >= 0 && card.left >= 0 &&
                 card.right <= innerWidth && card.bottom <= floor, target: step.target }
      })()
    JS
  end
end
