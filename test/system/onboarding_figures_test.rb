# frozen_string_literal: true

require "application_system_test_case"

class OnboardingFiguresTest < ApplicationSystemTestCase
  test "hidden tour figures wait for the shown ones, then all of them are fetched" do
    visit root_path
    within(first(".landing-ticket")) do
      fill_in "Your email", with: "stranger@example.com"
      click_button "Start your voyage"
    end
    assert_current_path onboarding_path(step: "character")
    assert_selector ".scene__figure", visible: :all, minimum: 2

    timings = nil
    Timeout.timeout(10) do
      loop do
        timings = page.evaluate_script(<<~JS)
          (() => {
            const entries = performance.getEntriesByType("resource").filter((entry) => entry.name.includes("/figures/"))
            const fetched = Object.fromEntries(entries.map((entry) =>
              [ new URL(entry.name).pathname, { start: entry.startTime, end: entry.responseEnd } ]))
            const figures = [ ...document.querySelectorAll(".scene__figure") ].map((img) =>
              ({ src: new URL(img.src).pathname, complete: img.complete && img.naturalWidth > 0 }))
            const scene = document.querySelector(".scene").dataset
            const initial = [ `/figures/nova-${scene.figure}.webp`, `/figures/cecil-${scene.npcFigure}.webp` ]
            return { fetched, figures, initial }
          })()
        JS
        break if timings["figures"].all? { |figure| figure["complete"] && timings["fetched"][figure["src"]] }

        sleep 0.2
      end
    end

    shown, hidden = timings["figures"].partition { |figure| timings["initial"].include?(figure["src"]) }
    assert_equal 2, shown.size
    assert_operator hidden.size, :>, 10
    shown_done = shown.map { |figure| timings["fetched"].fetch(figure["src"])["end"] }.max
    hidden.each do |figure|
      assert_operator timings["fetched"].fetch(figure["src"])["start"], :>=, shown_done, figure["src"]
    end
    File.write(Rails.root.join("tmp/screenshots/onboarding-figure-timings.json"), JSON.pretty_generate(timings))
  end
end
