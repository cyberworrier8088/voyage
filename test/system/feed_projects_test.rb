# frozen_string_literal: true

require "application_system_test_case"

class FeedProjectsTest < ApplicationSystemTestCase
  OVERLAP_JS = <<~JS
    (() => {
      const boxes = [...document.querySelectorAll(".project-card")].map((card) => card.getBoundingClientRect())
      return boxes.some((a, i) => boxes.some((b, j) => i < j && a.left < b.right - 1 && b.left < a.right - 1 &&
                                                       a.top < b.bottom - 1 && b.top < a.bottom - 1))
    })()
  JS

  setup do
    sign_in_as create_user(username: "cornifer")
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
    thumbnail = "#{Capybara.current_session.server.base_url}/og.jpg"

    titles = [ "Pixel weather station", "Icewind Suite (Dirge of Coppelia / Nemesis of Coppelius)", "Ledger",
               "Tram timetable for the whole city, with live delays", "Moss", "Synth", "Kiln monitor",
               "Chess clock", "Bird feeder camera", "Habit tracker", "Rover", "Notes" ]
    titles.each_with_index do |title, i|
      project = create_project(user: create_user(username: "maker#{i}"), title: title,
                               description: "A small build that does one thing well. " * (1 + (i % 3)))
      project.screenshot.purge unless (i % 4).zero?
      devlog = create_devlog(project)
      devlog.update_columns(created_at: (i * 47 + 3).minutes.ago)
      devlog.media.attach(screenshot_upload) if i % 4 == 1
      if i % 4 == 2
        DevlogTimelapse.create!(devlog: devlog, lapse_id: "lapse#{i}", name: "Session", hackatime_project: "thing",
                                playback_url: "https://cdn.lapse.example/#{i}.mp4", thumbnail_url: thumbnail,
                                duration: 600, recorded_at: 1.day.ago)
      end
    end
  end

  def theme(name) = page.execute_script("document.cookie = 'theme=#{name}; path=/'")

  # The masonry controller sets each span from a ResizeObserver callback, after `is-packed` is already on.
  def packed_without_overlap?
    eventually do
      page.evaluate_script("[...document.querySelectorAll('.project-card')].every((card) => card.style.gridRowEnd)") &&
        !page.evaluate_script(OVERLAP_JS)
    end
  end

  test "the projects tab packs cover cards and switches to rows that are kept on reload" do
    page.current_window.resize_to(1440, 1100)
    visit projects_feed_path
    assert_selector ".feed-projects.is-packed .project-card", count: 12
    assert_selector ".project-card .plate__art[title='Cover from a devlog']", count: 6
    assert packed_without_overlap?, "project cards overlap"

    click_on "List"
    assert_selector ".project-row", count: 12
    visit projects_feed_path
    assert_selector ".project-row", count: 12
    assert_selector ".view-switch a[aria-current=true][aria-label=List]"

    [ [ 1440, 1100 ], [ 375, 812 ] ].each do |width, height|
      page.current_window.resize_to(width, height)
      %w[light dark].each do |name|
        theme(name)
        %w[gallery list].each do |view|
          visit projects_feed_path(view: view)
          assert_selector(view == "list" ? ".project-row" : ".feed-projects.is-packed .project-card", count: 12)
          assert packed_without_overlap?, "project cards overlap" if view == "gallery"
          screenshot "feed/projects-#{view}-#{width}-#{name}"
        end
      end
    end
  end
end
