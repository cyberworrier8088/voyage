# frozen_string_literal: true

require "test_helper"

class PeopleListsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @fan = create_user(username: "cornifer")
    @banned = create_user(username: "zote")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)

    [ @fan, @banned ].each do |user|
      user.follow!(@owner)
      user.like!(@devlog)
    end
    @owner.follow!(@fan)
    @banned.update!(suspended_at: Time.current)
  end

  test "the owner opens follower, following and liker lists without suspended users" do
    sign_in_as @owner

    get profile_path(@owner.username)
    assert_select "button[data-action='dialog#open']", text: /1\s+follower\b/
    assert_select "turbo-frame#followers-list[src='#{profile_followers_path(@owner.username)}'][loading=lazy]"
    assert_select "turbo-frame#following-list[src='#{profile_following_path(@owner.username)}']"

    get profile_followers_path(@owner.username)
    assert_response :success
    assert_select "turbo-frame#followers-list a[href='#{profile_path('cornifer')}'][data-turbo-frame=_top]"
    assert_select "turbo-frame#followers-list li", count: 1

    get profile_following_path(@owner.username)
    assert_select "turbo-frame#following-list a[href='#{profile_path('cornifer')}']"

    get project_path(@project, view: "public")
    assert_select "turbo-frame#likers_devlog_#{@devlog.id}[src='#{devlog_likers_path(@devlog)}']"

    get devlog_likers_path(@devlog)
    assert_response :success
    assert_select "turbo-frame#likers_devlog_#{@devlog.id} a[href='#{profile_path('cornifer')}']"
    assert_select "turbo-frame#likers_devlog_#{@devlog.id} li", count: 1
    File.write(Rails.root.join("tmp/screenshots/people_lists_likers.html"), response.body)
  end

  test "nobody else can read the lists" do
    sign_in_as @fan

    get profile_path(@owner.username)
    assert_select "turbo-frame#followers-list", count: 0

    get profile_followers_path(@owner.username)
    assert_response :not_found
    get devlog_likers_path(@devlog)
    assert_response :not_found
  end
end
