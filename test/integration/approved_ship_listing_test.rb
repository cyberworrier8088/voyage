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
  end

  test "a reship under review leaves the approved ship on the profile and home page as it was approved" do
    edit_and_reship

    get profile_path("shipper")
    assert_select ".collection h3", text: "Step Tracker"
    assert_select ".collection", text: /Tracks steps\./
    assert_select ".collection", text: /Step Tracker 2/, count: 0
    assert_includes response.body, @approved_blob.filename.to_s
    assert_not_includes response.body, "v2.png"
    File.write(Rails.root.join("tmp/screenshots/approved-ship-on-profile.html").tap { |p| p.dirname.mkpath },
               response.body)

    delete sign_out_path
    get root_path
    assert_select ".landing-reel__card p", text: /Step Tracker(?! 2)/
  end

  test "a rejected reship still leaves the earlier approved ship listed" do
    edit_and_reship
    @project.reject!(reviewer: @reviewer, reason: "The maps crash.")

    get profile_path("shipper")
    assert_select ".collection h3", text: "Step Tracker"
  end

  test "an approved reship replaces the listed ship with the new content" do
    edit_and_reship
    @project.approve!(reviewer: @reviewer, message: "Better.", justification: "Checks out.")

    get profile_path("shipper")
    assert_select ".collection h3", text: "Step Tracker 2"
    assert_select ".collection h3", count: 1
  end

  test "a reverted approval takes the ship off the profile" do
    @project.revert!(actor: create_user(admin: true), reason: "Not finished.")

    get profile_path("shipper")
    assert_select ".collection h3", count: 0
    assert_equal "reverted", @project.ship_snapshots.sole.verdict
  end
end
