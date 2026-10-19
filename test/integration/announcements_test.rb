# frozen_string_literal: true

require "test_helper"

class AnnouncementsTest < ActionDispatch::IntegrationTest
  test "non-admins get a 404 on every admin announcements route" do
    announcement = Announcement.create!(title: "Hello", body: "x", published: true)
    sign_in_as create_reviewer

    get admin_announcements_path
    assert_response :not_found
    post admin_announcements_path, params: { announcement: { title: "Hacked", body: "x" } }
    assert_response :not_found
    delete admin_announcement_path(announcement)
    assert_response :not_found
    assert Announcement.exists?(announcement.id)
  end

  test "an admin writes one with an image, then a participant reads it on the map" do
    admin = sign_in_as create_user(admin: true)

    post admin_announcements_path, params: { announcement: {
      title: "Round two is open", published: "0", images: [ screenshot_upload ],
      body: "## Bring something finished\n\nThe shop restocks on Friday."
    } }
    announcement = Announcement.sole
    assert_redirected_to edit_admin_announcement_path(announcement)
    assert announcement.draft?
    assert_equal 1, announcement.images.count
    assert_equal admin, announcement.created_by

    follow_redirect!
    assert_select "button", text: "Insert"
    assert_select "body", text: /Draft/

    image_url = rails_blob_path(announcement.images.first, only_path: true)
    patch admin_announcement_path(announcement), params: { announcement: {
      published: "1", body: "## Bring something finished\n\n![Map](#{image_url})"
    } }
    announcement.reload
    assert announcement.published?
    assert_not_nil announcement.published_at

    maker = sign_in_as create_user
    get overview_path
    assert_response :success
    assert_select "dialog#announcements[data-announcements-open-value=true]" do
      assert_select "h1", text: "Round two is open"
      assert_select ".announcement__author", text: admin.display_name
      assert_select "h2", text: "Bring something finished"
      assert_select "img[src=?]", image_url
    end
    assert_select ".notice-dot:not([hidden])"

    post announcements_read_path
    assert_response :no_content
    assert_not_nil maker.reload.announcements_read_at

    get overview_path
    assert_select "dialog#announcements[data-announcements-open-value=false]"
    assert_select ".notice-dot[hidden]"

    get project_path(create_project(user: maker))
    assert_select "dialog#announcements[data-announcements-open-value=false]"
    assert_select "button", text: "Announcements"
  end

  test "drafts are shown to admins only, and a later publish reopens the feed" do
    maker = create_user(announcements_read_at: 1.minute.ago)
    Announcement.create!(title: "Old news", body: "x", published: true, published_at: 1.hour.ago)
    Announcement.create!(title: "Not yet", body: "x", published: false)

    sign_in_as maker
    get overview_path
    assert_select "dialog#announcements[data-announcements-open-value=false]"
    assert_select "h1", text: "Not yet", count: 0

    Announcement.create!(title: "Fresh", body: "x", published: true)
    get overview_path
    assert_select "dialog#announcements[data-announcements-open-value=true]"
    assert_select "article[data-announcements-target=item]:not([hidden]) h1", text: "Fresh"

    sign_in_as create_user(admin: true)
    get overview_path(announcements: 1)
    assert_select "dialog#announcements[data-announcements-open-value=true]"
    assert_select ".announcement--draft h1", text: "Not yet"
  end

  test "a signed-out visitor can open the feed from the menu but is never interrupted" do
    Announcement.create!(title: "Hello", body: "x", published: true)

    get overview_path
    assert_response :success
    assert_select "dialog#announcements[data-announcements-open-value=false]"
    assert_select ".notice-dot[hidden]"

    post announcements_read_path
    assert_redirected_to root_path
  end
end
