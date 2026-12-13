# frozen_string_literal: true

require "application_system_test_case"

class FeedCardsSystemTest < ApplicationSystemTestCase
  THUMB = "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='160' height='90'>" \
          "<rect width='160' height='90' fill='%23557'/></svg>"

  setup do
    @viewer = create_user(username: "cornifer")
    busy = create_devlog(create_project(user: create_user(username: "tiso"), title: "Busy"))
    busy.update_columns(created_at: 3.hours.ago)
    @viewer.like!(busy)
    6.times { |i| DevlogComment.create!(devlog: busy, author: busy.user, body: "Note #{i}") }

    @quiet = create_devlog(create_project(user: create_user(username: "hornet"), title: "Needle Sharpener"),
                           body: "Sharpened the needle and wired it up to the coins page.")
    @quiet.update_columns(created_at: 2.hours.ago, covered_seconds: 100)

    @project = create_project(user: create_user(username: "bramric_the_cartographer"),
                              title: "Icewind Suite (Dirge of Coppelia / Nemesis of Coppelius)")
    @mixed = create_devlog(@project, media: [ screenshot_upload ],
                                     body: "Soldered the rotary encoder and got the firmware reading it cleanly. " * 6)
    @mixed.update_columns(created_at: 1.hour.ago)
    timelapse(@mixed, "tl-ok")
    timelapse(@mixed, "tl-gone", unavailable_at: 1.day.ago)

    sign_in_as(@viewer)
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
  end

  def timelapse(devlog, id, **attrs)
    DevlogTimelapse.create!({ devlog: devlog, lapse_id: id, name: "Encoder wiring", hackatime_project: "thing",
                              playback_url: "https://cdn.lapse.example/#{id}.mp4", thumbnail_url: THUMB,
                              duration: 754, recorded_at: Time.zone.local(2026, 12, 3, 10) }.merge(attrs))
  end

  def shoot(name)
    screenshot("feed/#{name}-light")
    page.execute_script("document.documentElement.dataset.theme = 'dark'")
    screenshot("feed/#{name}-dark")
    page.execute_script("delete document.documentElement.dataset.theme")
  end

  def top(selector) = page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().top")

  test "a devlog with more than four media items pages through them with dots" do
    paged = create_devlog(create_project(user: create_user(username: "quirrel"), title: "Paged"),
                          media: Array.new(5) { |i| screenshot_upload(as: "shot-#{i}.png") })
    visit feed_path

    within("##{dom_id(paged, :feed)}") do
      track = find(".devlog-media-pages")
      assert_selector ".devlog-media-dot", count: 2
      assert_selector ".devlog-media-dot[aria-current=true]", count: 1
      shoot("media-pages-first")

      find(".devlog-media-dot[aria-label='Page 2 of 2']").click
      assert_selector ".devlog-media-dot[aria-label='Page 2 of 2'][aria-current=true]"
      page.document.synchronize do
        raise Capybara::ExpectationNotMet unless track.evaluate_script("this.scrollLeft + this.clientWidth >= this.scrollWidth - 1")
      end
      shoot("media-pages-second")

      track.execute_script("this.scrollTo({ left: 0 })")
      assert_selector ".devlog-media-dot[aria-label='Page 1 of 2'][aria-current=true]"

      page.driver.browser.action.move_to(track.native).click_and_hold.move_by(-200, 0).release.perform
      assert_selector ".devlog-media-dot[aria-label='Page 2 of 2'][aria-current=true]"
      page.document.synchronize do
        raise Capybara::ExpectationNotMet unless track.evaluate_script("this.scrollLeft + this.clientWidth >= this.scrollWidth - 1")
      end
      shoot("media-pages-dragged")
    end
  end

  test "feed cards lead with the title and keep timelapses in the media grid at desktop and phone widths" do
    [ [ 1440, 1100 ], [ 375, 812 ] ].each do |width, height|
      page.current_window.resize_to(width, height)
      visit feed_path

      within("##{dom_id(@quiet, :feed)}") do
        assert_button "Like"
        assert_text "Comment"
        assert_no_text "of work"
      end
      within("##{dom_id(@mixed, :feed)}") do
        assert_selector ".devlog-media--grid .lapse-card__video[poster]"
        assert_text "No longer on Lapse"
      end

      deck = "##{dom_id(@mixed, :feed)} .devlog-card__deck"
      assert_in_delta top("#{deck} [aria-pressed]"), top("#{deck} .project-links"), 8
      title_lines = page.evaluate_script(<<~JS)
        (() => { const t = document.querySelector("##{dom_id(@mixed, :feed)} .feed-card__title");
                 return Math.round(t.getBoundingClientRect().height / parseFloat(getComputedStyle(t).lineHeight)); })()
      JS
      assert_operator title_lines, :<=, 2

      shoot("cards-#{width}")
      visit project_path(@project)
      assert_selector ".devlog-media--grid .lapse-card__media", count: 2
      scroll_to find(".devlog-media--grid"), align: :center
      shoot("project-#{width}")
    end
  end
end
