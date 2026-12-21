require "application_system_test_case"

class MapTouchCursorTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :map_touch_chrome }

  setup do
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844,
                                                              deviceScaleFactor: 1, mobile: true)
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "the map allows page scrolling until touch cursor mode is enabled" do
    sign_in_as create_veteran
    visit overview_path

    toggle = find("button[aria-label='Touch cursor']")
    assert_equal "false", toggle["aria-pressed"]
    assert_equal "pan-y pinch-zoom", evaluate_script("getComputedStyle(document.querySelector('.overview__stage-svg')).touchAction")
    toggle.click
    assert_equal "true", toggle["aria-pressed"]
    assert_equal "pinch-zoom", evaluate_script("getComputedStyle(document.querySelector('.overview__stage-svg')).touchAction")
    screenshot "map-touch-mode"
    toggle.click
    assert_equal "false", toggle["aria-pressed"]
  end

  test "dragging on the map moves the touch cursor without opening a region" do
    sign_in_as create_veteran
    visit overview_path
    assert_selector ".map-cursor--self", visible: :all
    find("button[aria-label='Touch cursor']").click

    page.execute_script(<<~JS)
      const map = document.querySelector(".overview__stage-svg")
      const box = map.getBoundingClientRect()
      window.touchPoint = { x: box.left + box.width / 2, y: box.top + box.height / 2 }
      const send = (type, x, y) => map.dispatchEvent(new PointerEvent(type, {
        bubbles: true, pointerType: "touch", pointerId: 7, isPrimary: true, clientX: x, clientY: y
      }))
      window.sendTouch = send
      send("pointerdown", touchPoint.x, touchPoint.y)
      send("pointermove", touchPoint.x + 30, touchPoint.y + 20)
    JS
    assert_selector ".map-cursor--self.map-cursor--touch", visible: :visible
    screenshot "map-touch-cursor"

    prevented = page.evaluate_script(<<~JS)
      (() => {
        sendTouch("pointerup", touchPoint.x + 30, touchPoint.y + 20)
        const click = new MouseEvent("click", { bubbles: true, cancelable: true, detail: 1 })
        document.querySelector(".overview__stage-svg").dispatchEvent(click)
        return click.defaultPrevented
      })()
    JS
    assert_equal true, prevented
    assert_selector ".map-cursor--self", visible: :hidden
  end
end
