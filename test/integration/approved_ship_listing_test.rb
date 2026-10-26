# frozen_string_literal: true

require "test_helper"

class ApprovedShipListingTest < ActionDispatch::IntegrationTest
  SHIP_TAGS = { project_type: "software", platforms: %w[web] }.freeze

  setup do
    @owner = create_user(username: "shipper")
    @project = create_shipped_project(user: @owner, title: "Step Tracker", description: "Tracks steps.")
    @reviewer = create_reviewer
    @project.approve!(reviewer: @reviewer, message: "Good.", justification: "Checks out.")
    @approved_blob = @project.reload.screenshot.blob
  end

  def edit_and_reship
    sign_in_as @owner
    patch project_path(@project), params: { project: { title: "Step Tracker 2", description: "Now with maps.",
                                                       screenshot: screenshot_upload(as: "v2.png"),
                                                       hackatime_project_names: @project.hackatime_links.map(&:hackatime_project_name) } }
    post ship_project_path(@project), params: { project: SHIP_TAGS.merge(reship_summary: "Added maps.") }
    assert @project.reload.submitted?
    delete sign_out_path
  end

  def reel_titles
    get root_path
    css_select("a.landing-reel__card p").map { |p| p.children.first.text.strip }
  end

  test "a reship under review leaves the approved ship in the home reel as it was approved" do
    edit_and_reship

    assert_equal [ "Step Tracker" ], reel_titles.uniq
    assert_includes response.body, @approved_blob.filename.to_s
    assert_not_includes response.body, "v2.png"
    File.write(Rails.root.join("tmp/screenshots/approved-ship-in-reel.html").tap { |p| p.dirname.mkpath },
               response.body)
  end

  test "a rejected reship still leaves the earlier approved ship in the reel" do
    edit_and_reship
    @project.reject!(reviewer: @reviewer, reason: "The maps crash.")

    assert_equal [ "Step Tracker" ], reel_titles.uniq
  end

  test "an approved reship replaces the reel entry with the new content" do
    edit_and_reship
    @project.approve!(reviewer: @reviewer, message: "Better.", justification: "Checks out.")

    assert_equal [ "Step Tracker 2" ], reel_titles.uniq
  end

  test "a reverted approval takes the ship out of the reel" do
    @project.revert!(actor: create_user(admin: true), reason: "Not finished.")

    assert_empty reel_titles
    assert_equal "reverted", @project.ship_snapshots.sole.verdict
  end
end
