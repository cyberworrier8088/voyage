require "application_system_test_case"

class MapRevealTest < ApplicationSystemTestCase
  STAGE_OPACITY = "getComputedStyle(document.querySelector('.map-stage__zoom')).opacity"

  setup { create_published_campaign(region_id: 1) }

  test "the map is revealed once its images have loaded" do
    visit "/home"
    assert_selector ".overview.overview--art-ready"
    assert_selector "image.map-art", count: WorldMap::STATES.size
    screenshot "map-reveal-shown"
  end

  test "an image that fails to load does not keep the map hidden" do
    visit "/home"
    assert_selector ".overview.overview--art-ready"

    page.execute_script(<<~JS)
      document.querySelector("image.map-art").setAttribute("href", "/map3/missing.webp")
      const root = document.querySelector(".overview")
      root.classList.remove("overview--art-ready", "overview--art-instant")
      root.dataset.controller = root.dataset.controller.replace("explore", "")
      requestAnimationFrame(() => { root.dataset.controller += " explore" })
    JS
    assert_selector ".overview.overview--art-ready"
  end

  test "without the script the map stays hidden, then shows at the time limit" do
    visit "/home"
    assert_selector ".overview.overview--art-ready"

    page.execute_script("document.querySelector('.overview').classList.remove('overview--art-ready', 'overview--art-instant')")
    assert_equal "0", page.evaluate_script(STAGE_OPACITY)
    page.save_screenshot(Rails.root.join("tmp/screenshots/map-reveal-hidden.png"))

    sleep 3.2
    assert_equal "1", page.evaluate_script(STAGE_OPACITY)

    page.execute_script(<<~JS)
      const now = performance.now.bind(performance)
      let calls = 0
      performance.now = () => now() + 1000 * calls++
      window.lowestOpacity = 1
      const sample = () => {
        window.lowestOpacity = Math.min(window.lowestOpacity, Number(#{STAGE_OPACITY}))
        requestAnimationFrame(sample)
      }
      sample()
      const root = document.querySelector(".overview")
      root.dataset.controller = root.dataset.controller.replace("explore", "")
      requestAnimationFrame(() => { root.dataset.controller += " explore" })
    JS
    assert_selector ".overview.overview--art-ready"
    sleep 0.4
    assert_equal 1, page.evaluate_script("window.lowestOpacity"), "images that finish after the time limit hid the map again"
  end
end
