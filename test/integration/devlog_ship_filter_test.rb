# frozen_string_literal: true

require "test_helper"

class DevlogShipFilterTest < ActionDispatch::IntegrationTest
  FIRST = "Parsed the tracking number and printed the carrier it belongs to."
  SECOND = "Saved packages to a JSON file so they can be checked again later."
  LATER = "Started on a watch mode that polls every package once an hour."

  setup do
    travel_to(Time.zone.local(2026, 11, 30, 12)) { @project = create_project(user: create_veteran(username: "quirrel")) }
    travel_to(Time.zone.local(2026, 12, 1, 12)) { create_devlog(@project, body: FIRST) }
    travel_to(Time.zone.local(2026, 12, 2, 12)) { @project.ship!(actor: @project.user) }
    travel_to(Time.zone.local(2026, 12, 3, 12)) { release_project(@project.reload) }
    travel_to(Time.zone.local(2026, 12, 4, 12)) { create_devlog(@project.reload, body: SECOND) }
    travel_to(Time.zone.local(2026, 12, 5, 12)) { @project.reload.ship!(actor: @project.user, summary: "Saved packages.") }
    travel_to(Time.zone.local(2026, 12, 6, 12)) { release_project(@project.reload) }
    travel_to(Time.zone.local(2026, 12, 7, 12)) { create_devlog(@project.reload, body: LATER) }
    @project.reload
  end

  def save_page(name)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/#{name}.html"), response.body)
  end

  test "the public page marks each ship between the devlogs written around it" do
    get project_path(@project)

    assert_response :success
    rows = css_select(".devlog-timeline > li").map { |row| row.text.squish }
    assert_equal 5, rows.size
    assert_match(/watch mode/, rows[0])
    assert_match(/\AShip 2/, rows[1])
    assert_match(/JSON file/, rows[2])
    assert_match(/\AShip 1/, rows[3])
    assert_match(/tracking number/, rows[4])
    assert_select ".devlog-timeline a[href=?]", project_path(@project, ship: 2), text: "Ship 2"
    save_page "devlog_ship_timeline"
  end

  test "a ship number in the address limits the page to that ship's devlogs" do
    get project_path(@project, ship: 2)

    assert_response :success
    assert_select ".devlog-timeline > li", count: 1
    assert_select ".devlog-timeline", text: /JSON file/
    assert_select "a[href=?]", project_path(@project), text: "All devlogs"
    save_page "devlog_ship_filter"

    get project_path(@project, ship: 1)
    assert_select ".devlog-timeline > li", count: 1
    assert_select ".devlog-timeline", text: /tracking number/
  end

  test "a ship number the project never reached shows every devlog" do
    %w[9 0 abc].each do |value|
      get project_path(@project, ship: value)

      assert_response :success
      assert_select ".devlog-timeline > li", count: 5
    end
  end

  test "the Airtable row counts the round's devlogs and links to them" do
    review = @project.hour_reviews.live.newest_first.first

    additional = Airtable::YswsRow.for(review)[Airtable::YswsRow::ADDITIONAL_FIELD]

    covered = format("%.2f", @project.devlogs.find_by!(body: SECOND).covered_seconds / 3600.0)
    assert_includes additional, "Reship: yes (ship #2)"
    assert_includes additional, "Devlogs: 1 covering #{covered}h at " \
                                "#{Rails.application.config.app_url}#{project_path(@project, ship: 2)}"
  end
end
