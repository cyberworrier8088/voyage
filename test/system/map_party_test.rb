require "application_system_test_case"

class MapPartyTest < ApplicationSystemTestCase
  test "two voyagers on the map see each other's cursors" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      page.execute_script("document.querySelector('.overview__stage').click()")
      assert_selector ".overview--explored"
      assert_selector ".overview__explore", visible: :visible
      assert_selector ".overview__hail[inert]", visible: :all
    end

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      page.execute_script("document.querySelector('.overview__stage').click()")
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
      click_button "Leave the map"
      assert_no_selector ".overview--explored"
      assert_no_selector ".map-cursor__name"
      assert_no_match(/view=map/, current_url)
    end
  end

  test "coming back from a region lands on the map itself" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    campaign = create_published_campaign(region_id: 1)
    sign_in_as(ash)
    visit map_region_path(campaign.region_id)
    click_link "Back to the map"
    assert_selector ".overview--explored"
    assert_selector ".overview__hail[inert]", visible: :all
  end

  test "a newcomer sees who is already on the map, and their own cursor wears their face" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      page.execute_script("document.querySelector('.overview__stage').click()")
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
      page.execute_script("document.querySelector('.overview__stage').click()")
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

  test "a reaction pops beside the sender's cursor, and shows faintly to whoever is only looking" do
    ash = create_veteran(name: "Ash", email: "ash@example.com", username: "ash")
    birch = create_veteran(name: "Birch", email: "birch@example.com", username: "birch")

    using_session(:ash) do
      sign_in_as(ash)
      visit overview_path
      page.execute_script("document.querySelector('.overview__stage').click()")
      assert_selector ".overview--explored"
    end

    using_session(:birch) do
      sign_in_as(birch)
      visit overview_path
      page.execute_script("document.querySelector('.overview__stage').click()")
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
      page.save_screenshot("/home/phthallo/.claude/jobs/f62a17cf/tmp/emote.png")
      click_button "Leave the map"
      assert_no_selector ".overview--explored"
    end

    using_session(:birch) do
      assert_no_selector ".emote-bar.is-cooling", wait: 5
      find(".emote-bar__key", match: :first).click
    end

    using_session(:ash) do
      assert_selector ".map-emote--ambient img[alt=yay]", wait: 5
      sleep 0.4
      page.save_screenshot("/home/phthallo/.claude/jobs/f62a17cf/tmp/emote_ambient.png")
    end
  end
end
