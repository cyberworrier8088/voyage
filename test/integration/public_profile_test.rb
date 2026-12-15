# frozen_string_literal: true

require "test_helper"

class PublicProfileTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric",
                        experience_level: "experienced", guild: "Thorn",
                        email: "bram@example.com", name: "Real Name")
  end

  test "nothing identifying the person is anywhere on it" do
    get profile_path("bramric")

    assert_no_match(/bram@example\.com/, response.body)
    assert_no_match(/Real Name/, response.body)
    assert_no_match(/#{@user.hca_id}/, response.body)
  end

  test "the circuit panel leaves out hidden members" do
    shown = create_user(username: "elderbug")
    banned = create_user(username: "tiso")
    suspended = create_user(username: "millibelle")
    create_circuit(@user, shown, banned, suspended)
    banned.update_column(:hackatime_trust_level, User::HACKATIME_BANNED_LEVEL)
    suspended.update_column(:suspended_at, Time.current)

    get profile_path("bramric")

    assert_select "[data-testid=profile-circuit]", text: /@elderbug/
    assert_select "[data-testid=profile-circuit]", text: /@tiso|@millibelle/, count: 0
  end

  test "every created project is listed with its status, except the tutorial one" do
    create_project(user: @user, title: "Just Started")
    create_shipped_project(user: @user, title: "Still In Review")
    approved = create_shipped_project(user: @user, title: "Got Through")
    approved.approve!(reviewer: create_reviewer, message: "Good.", justification: "It works.")
    create_project(user: @user, title: "Practice project", tutorial: true)

    get profile_path("bramric")

    assert_select ".profile__count", text: "1 approved"
    assert_select "h3.ship-card__title", count: 2
    assert_select "a[href=?]", profile_projects_path("bramric"), text: "See all 3"

    get profile_projects_path("bramric")

    assert_select "h3", text: "Just Started"
    assert_select "h3", text: "Still In Review"
    assert_select "h3", text: "Got Through"
    assert_no_match(/Practice project/, response.body)
    assert_select "h3.ship-card__title", count: 3
  end

  test "the owner sees the next project card until two projects fill the preview" do
    sign_in_as(@user)
    create_project(user: @user, title: "First")

    get profile_path("bramric")

    assert_select "#profile-projects a[href=?]", profile_projects_path("bramric"), text: "Projects"
    assert_select ".ship-card--next", count: 1

    create_project(user: @user, title: "Second")
    get profile_path("bramric")

    assert_select "h3.ship-card__title", count: 2
    assert_select ".ship-card--next", count: 0

    get profile_projects_path("bramric")

    assert_select ".ship-card--next", count: 1
    File.write(Rails.root.join("tmp/profile_projects_owner.html"), response.body)
  end

  test "recent activity lists devlogs, likes and comments, newest first, five at most" do
    @user.update_column(:created_at, 30.days.ago)
    other = create_user(username: "elderbug")
    theirs = create_shipped_project(user: other, title: "Their Thing")
    their_devlog = create_devlog(theirs)
    mine = create_shipped_project(user: @user, title: "My Thing")
    ProjectEvent.where(project: mine).update_all(created_at: 7.days.ago)
    create_devlog(mine, created_at: 6.days.ago)
    @user.like!(their_devlog)
    Like.where(liker: @user).update_all(created_at: 5.days.ago)
    their_devlog.devlog_comments.create!(author: @user, body: "Nice.", created_at: 4.days.ago)
    other.profile_comments.create!(author: @user, body: "Hello.", created_at: 3.days.ago)
    create_devlog(mine, body: "Added a second feature and tidied up the first one a lot.", created_at: 2.days.ago)
    create_devlog(mine, body: "Shipped a third change that rounds out this week's work.", created_at: 1.day.ago)
    @user.profile_comments.create!(author: other, body: "Not yours.")
    LedgerEntry.where(user: @user).update_all(created_at: 8.days.ago)

    get profile_path("bramric")

    assert_select "[data-testid=profile-activity] .activity-item", count: 5
    rows = css_select("[data-testid=profile-activity] .activity-item").map(&:text).map(&:squish)
    assert_match(/Posted a devlog on My Thing/, rows[0])
    assert_match(/Posted a devlog on My Thing/, rows[1])
    assert_match(/Left a comment on @elderbug's profile/, rows[2])
    assert_match(/Commented on Their Thing by @elderbug/, rows[3])
    assert_match(/Liked a devlog on Their Thing by @elderbug/, rows[4])
  end

  test "activity on a hidden account's work is not shown" do
    other = create_user(username: "millibelle")
    their_devlog = create_devlog(create_shipped_project(user: other))
    @user.like!(their_devlog)
    other.update_column(:suspended_at, Time.current)

    get profile_path("bramric")

    assert_select "[data-testid=profile-activity] .activity-item", count: 1
    assert_select "[data-testid=profile-activity]", text: /Joined/
    assert_select "[data-testid=profile-activity]", text: /Liked/, count: 0
  end

  test "a name that has been renamed away from still finds the page" do
    @user.rename!("corr")

    get profile_path("bramric")

    assert_redirected_to profile_path("corr")
    assert_equal 301, response.status
  end

  test "the share card says nothing about the person either" do
    get profile_path("bramric")

    description = css_select("meta[property='og:description']").first["content"]

    assert_no_match(/bram@example\.com/, description)
    assert_no_match(/Real Name/, description)
    assert_match(/coins? earned/, description)
    assert_no_match(/experienced/, description)
  end

  test "a suspended account's page is gone for everyone but admins, who see a banner" do
    @user.update_column(:suspended_at, Time.current)

    get profile_path(@user.username)

    assert_response :not_found

    sign_in_as(create_user(admin: true))
    get profile_path(@user.username)
    assert_select "body", text: /has been suspended/
  end
end
