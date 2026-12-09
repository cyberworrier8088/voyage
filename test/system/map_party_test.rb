require "application_system_test_case"

class MapPartySystemTest < ApplicationSystemTestCase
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
      assert_selector "[data-cursors-target=count]", exact_text: "1 other voyager", wait: 5
    end
    birch_at = -> { using_session(:ash) { find(".map-cursor:not(.map-cursor--self)")[:style] } }
    joined_at = birch_at.call

    using_session(:birch) do
      sleep 0.3
      page.execute_script(<<~JS)
        const stage = document.querySelector('.overview__stage')
        const box = stage.getBoundingClientRect()
        stage.dispatchEvent(new PointerEvent('pointermove', {
          clientX: box.left + box.width / 4, clientY: box.top + box.height / 4, bubbles: true, pointerType: 'mouse'
        }))
      JS
    end

    assert eventually(timeout: 5) { birch_at.call != joined_at }, "a later move reaches the other browser"

    using_session(:birch) do
      page.execute_script("window.dispatchEvent(new Event('blur'))")
    end

    using_session(:ash) do
      assert_no_selector ".map-cursor__name", text: "@birch", wait: 5
      assert_selector "[data-cursors-target=count]", visible: :hidden
    end

    using_session(:birch) do
      page.execute_script("window.dispatchEvent(new Event('focus'))")
    end

    using_session(:ash) do
      assert_selector ".map-cursor__name", text: "@birch", wait: 5
    end
  end
end
