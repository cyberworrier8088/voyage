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

    using_session(:birch) do
      assert_selector ".map-chat-hint:not(.is-faded)", visible: :visible
      screenshot("map_chat_hint")
      find("body").send_keys("t")
      assert_selector ".map-chat-hint.is-faded"
      find(".map-chat__input").send_keys("hello")
    end

    using_session(:ash) do
      assert_selector ".map-cursor:not(.map-cursor--self) .map-chat", exact_text: "hello", wait: 5
      screenshot("map_chat_typing")
    end

    using_session(:birch) do
      find(".map-chat__input").send_keys(*Array.new(3, :backspace))
    end
    using_session(:ash) do
      assert_selector ".map-cursor:not(.map-cursor--self) .map-chat", exact_text: "he", wait: 5
    end
    using_session(:birch) do
      find(".map-chat__input").send_keys("y", :enter)
      assert_no_selector ".map-chat__input"
      assert_selector ".map-cursor--self .map-chat", exact_text: "hey"
    end

    assert eventually(timeout: 5) { MapChatMessage.exists?(user: birch, body: "hey") }, "the bubble is logged when Enter ends it"
    assert_includes MapChatMessage.find_by(user: birch, body: "hey").shown, "hello"
  end

  test "staff switching cursors off clears every open map at once and holds against a tampered client" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      assert_selector ".emote-bar", visible: :visible
    end
    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      assert_selector ".overview--explored"
      sleep 1
      move_pointer(0.5)
    end
    using_session(:ash) { assert_selector ".map-cursor__name", text: "@birch", wait: 10 }

    Setting.current.update!(map_cursors_enabled: false)

    using_session(:ash) do
      assert_no_selector ".map-cursor__name", text: "@birch", wait: 5
      assert_selector ".emote-bar", visible: :hidden
      screenshot("map_cursors_switched_off")
    end
    using_session(:birch) do
      page.execute_script(<<~JS)
        const cursors = Stimulus.controllers.find((c) => c.identifier === "cursors")
        cursors.subscription.perform("move", { x: 0.3, y: 0.3 })
        cursors.subscription.perform("emote", { index: 0, x: 0.3, y: 0.3 })
      JS
    end
    using_session(:ash) do
      sleep 1
      assert_no_selector ".map-cursor"
      assert_no_selector ".map-emote"
    end

    Setting.current.update!(map_cursors_enabled: true)

    using_session(:birch) { move_pointer(0.25) }
    using_session(:ash) do
      assert_selector ".map-cursor__name", text: "@birch", wait: 5
      assert_selector ".emote-bar", visible: :visible
    end
  end

  private

  def move_pointer(fraction)
    page.execute_script(<<~JS)
      const stage = document.querySelector('.overview__stage')
      const box = stage.getBoundingClientRect()
      stage.dispatchEvent(new PointerEvent('pointermove', {
        clientX: box.left + box.width * #{fraction}, clientY: box.top + box.height * #{fraction}, bubbles: true, pointerType: 'mouse'
      }))
    JS
  end
end
