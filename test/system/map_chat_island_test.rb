require "application_system_test_case"

class MapChatIslandSystemTest < ApplicationSystemTestCase
  setup do
    sign_in_as(create_veteran(name: "Ash", email: "ash@example.com", username: "ash"))
  end

  test "T opens chat while an island's side panel has focus" do
    %w[tbh fishing].each do |region|
      visit "/map/#{region}"
      assert_selector ".map-panel[data-region=#{region}]", visible: :visible
      assert eventually(timeout: 5) {
        page.evaluate_script("document.activeElement.closest('.map-panel')?.dataset.region") == region
      }, "opening the island focuses its panel"

      press_t_over_map
      assert_selector ".map-chat__input", visible: :visible
      screenshot("map_chat_#{region}_panel")
      find(".map-chat__input").send_keys(:escape)
      assert_no_selector ".map-chat__input"
    end
  end

  test "T opens chat on the main map after an emote button was clicked" do
    visit overview_path
    assert_selector ".emote-bar", visible: :visible
    first(".emote-bar__key").click
    assert page.evaluate_script("document.activeElement.classList.contains('emote-bar__key')")

    press_t_over_map
    assert_selector ".map-chat__input", visible: :visible
    screenshot("map_chat_after_emote")
  end

  test "the chat bubble keeps following the cursor over the fishing water" do
    visit "/map/fishing"
    assert_selector ".fishing-spot", visible: :visible
    press_t_over_map
    assert_selector ".map-chat__input", visible: :visible

    before = page.evaluate_script("document.querySelector('.map-cursor--self').style.transform")
    page.execute_script(<<~JS)
      const water = document.querySelector('.fishing-spot__water')
      const box = water.getBoundingClientRect()
      water.dispatchEvent(new PointerEvent('pointermove', {
        clientX: box.left + box.width * 0.3, clientY: box.top + box.height * 0.3, bubbles: true, pointerType: 'mouse'
      }))
    JS
    after = page.evaluate_script("document.querySelector('.map-cursor--self').style.transform")
    assert_not_equal before, after, "the chat bubble stayed where T was pressed"
    screenshot("map_chat_fishing_follow")
  end

  private

  def press_t_over_map
    page.execute_script(<<~JS)
      const stage = document.querySelector('.overview__stage')
      const box = stage.getBoundingClientRect()
      stage.dispatchEvent(new PointerEvent('pointermove', {
        clientX: box.left + box.width / 2, clientY: box.top + box.height / 2, bubbles: true, pointerType: 'mouse'
      }))
    JS
    page.driver.browser.switch_to.active_element.send_keys("t")
  end
end
