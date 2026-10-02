require "application_system_test_case"

class MapPartyTest < ApplicationSystemTestCase
  test "two voyagers on the map see each other's cursors" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      assert_selector ".overview--explored"
      assert_selector ".emote-bar", visible: :visible
      assert_selector ".home-book:not([inert])"
    end

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      assert_selector ".overview--explored"
      sleep 1
      page.execute_script(<<~JS)
        const stage = document.querySelector('.overview__stage')
        const box = stage.getBoundingClientRect()
        stage.dispatchEvent(new PointerEvent('pointermove', {
          clientX: box.left + box.width / 2, clientY: box.top + box.height / 2, bubbles: true, pointerType: 'mouse'
        }))
      JS
    end

    using_session(:ash) do
      assert_selector ".map-cursor__name", text: "@birch", wait: 10
      assert_selector "[data-cursors-target=count]", text: "1 other voyager on the map", wait: 5
    end
  end

  test "a voyager who hides their tab leaves the map and comes back when they return" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")
    move = <<~JS
      const stage = document.querySelector('.overview__stage')
      const box = stage.getBoundingClientRect()
      stage.dispatchEvent(new PointerEvent('pointermove', {
        clientX: box.left + box.width / 2, clientY: box.top + box.height / 2, bubbles: true, pointerType: 'mouse'
      }))
    JS
    visibility = ->(state) { <<~JS }
      Object.defineProperty(document, 'visibilityState', { value: '#{state}', configurable: true })
      document.dispatchEvent(new Event('visibilitychange'))
    JS

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      assert_selector ".overview--explored"
    end

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      assert_selector ".overview--explored"
      sleep 1
      page.execute_script(move)
    end

    using_session(:ash) { assert_selector ".map-cursor__name", text: "@birch", wait: 10 }

    using_session(:birch) { page.execute_script(visibility.("hidden")) }
    using_session(:ash) do
      assert_no_selector ".map-cursor__name", text: "@birch", wait: 10
      screenshot "map-party/hidden-tab-left"
    end

    using_session(:birch) do
      page.execute_script(visibility.("visible"))
      sleep 1
      page.execute_script(move)
    end
    using_session(:ash) { assert_selector ".map-cursor__name", text: "@birch", wait: 10 }
  end

  test "coming back from a region lands on the map itself" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    campaign = create_published_campaign(region_id: 1)
    sign_in_as(ash)
    visit map_region_path(campaign.region_id)
    click_link "Back to the map"
    assert_no_selector ".map-panel", visible: :visible
    assert_selector ".emote-bar", visible: :visible
    assert_selector ".home-book:not([inert])"
    assert_equal "/home", URI(current_url).request_uri
  end

  test "the own cursor follows the mouse over open water outside the map art" do
    sign_in_as(create_veteran(name: "Ash", email: "ash@example.com", username: "ash"))
    visit overview_path
    assert_selector ".overview--explored"

    x, y = page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector('.overview__stage').getBoundingClientRect()
        const map = document.querySelector('.overview__stage-svg').getBoundingClientRect()
        return [Math.round(map.right + (box.right - map.right) / 2), Math.round(box.top + box.height * 0.3)]
      })()
    JS
    page.driver.browser.action.move_to_location(x, y).perform

    assert_selector ".map-cursor--self", visible: :visible, wait: 5
    left = page.evaluate_script("document.querySelector('.map-cursor--self').getBoundingClientRect().left")
    assert_in_delta x, left, 4
    screenshot "map-cursor-water"
  end

  test "a newcomer sees who is already on the map, and their own cursor wears their face" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      assert_selector ".overview--explored"
      sleep 1
      page.execute_script(<<~JS)
        const stage = document.querySelector('.overview__stage')
        const box = stage.getBoundingClientRect()
        stage.dispatchEvent(new PointerEvent('pointermove', {
          clientX: box.left + box.width * 0.6, clientY: box.top + box.height * 0.45, bubbles: true, pointerType: 'mouse'
        }))
      JS
    end

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      assert_selector ".overview--explored"
      page.execute_script(<<~JS)
        const stage = document.querySelector('.overview__stage')
        const box = stage.getBoundingClientRect()
        stage.dispatchEvent(new PointerEvent('pointermove', {
          clientX: box.left + box.width * 0.35, clientY: box.top + box.height * 0.6, bubbles: true, pointerType: 'mouse'
        }))
      JS
      assert_selector ".map-cursor--self .map-cursor__name", text: "@ash", visible: :visible, wait: 5
      assert_selector ".map-cursor--self img.map-cursor__face"
      assert_selector ".map-cursor__name", text: "@birch", wait: 10
      assert_selector ".map-cursor__name", text: "@ash", count: 1
    end
  end

  test "a reaction pops beside the sender's cursor" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      assert_selector ".overview--explored"
    end

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      assert_selector ".overview--explored"
      sleep 1
      page.execute_script(<<~JS)
        const stage = document.querySelector('.overview__stage')
        const box = stage.getBoundingClientRect()
        stage.dispatchEvent(new PointerEvent('pointermove', {
          clientX: box.left + box.width / 2, clientY: box.top + box.height / 2, bubbles: true, pointerType: 'mouse'
        }))
      JS
      sleep 0.3
      find(".emote-bar__key", match: :first).click
      assert_selector ".emote-bar.is-cooling"
      assert_selector ".map-cursor--self .map-emote img[alt=yay]", visible: :visible
      page.execute_script(<<~JS)
        const stage = document.querySelector('.overview__stage')
        const box = stage.getBoundingClientRect()
        stage.dispatchEvent(new PointerEvent('pointermove', {
          clientX: box.left + box.width * 0.3, clientY: box.top + box.height * 0.3, bubbles: true, pointerType: 'mouse'
        }))
      JS
      assert_selector ".map-cursor--self .map-emote img[alt=yay]", visible: :visible
    end

    using_session(:ash) do
      assert_selector ".map-cursor .map-emote img[alt=yay]", wait: 5
      sleep 0.4
      screenshot "map-emote"
    end
  end
end
