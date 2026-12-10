# frozen_string_literal: true

require "test_helper"

class PeopleSearchTest < ActionDispatch::IntegrationTest
  setup do
    @member = sign_in_as(create_user(username: "seeker"))
  end

  def devlog_on(project, body)
    Devlog.insert_all!([ { project_id: project.id, user_id: project.user_id, body: body,
                           created_at: Time.current, updated_at: Time.current } ])
    Devlog.order(:id).last
  end

  test "members match by username prefix only, exact match first, without private fields" do
    create_user(username: "hornet_2", email: "hornet2@example.com", slack_id: "U0HORNET02", name: "Hornet Two")
    exact = create_user(username: "hornet", email: "hornet@example.com", slack_id: "U0HORNET01", name: "Hornet")
    create_user(username: "hornetsuspended", suspended_at: Time.current)
    create_user(username: "hornetbanned", hackatime_trust_level: User::HACKATIME_BANNED_LEVEL)
    create_user(username: "thornet")
    create_user(username: "lace", name: "Hornet Lace", email: "hornetlace@example.com")

    get people_search_path(q: "Hornet")
    assert_response :success
    File.write(Rails.root.join("tmp/screenshots/people_search_hornet.html"), response.body)

    hrefs = css_select(".palette__row").map { |row| row["href"] }
    assert_equal [ profile_path(exact.username), profile_path("hornet_2") ], hrefs
    assert_no_match(/example\.com|U0HORNET|Hornet Two|Hornet Lace|ident!/, response.body)
  end

  test "projects and devlogs match only where any visitor could already see them" do
    owner = create_user(username: "cornifer")
    shown = create_project(user: owner, title: "Lumafly lantern", status: :submitted)
    devlog = devlog_on(shown, "Wired the lumafly cage today")
    draft = create_project(user: owner, title: "Lumafly draft", status: :draft)
    draft_devlog = devlog_on(draft, "Sketched the lumafly jar")

    hidden_owner = create_user(username: "zote")
    banned_owner = create_user(username: "oro")
    excluded = [
      create_project(user: owner, title: "Lumafly tutorial", status: :submitted, tutorial: true),
      create_project(user: hidden_owner, title: "Lumafly suspended", status: :submitted),
      create_project(user: banned_owner, title: "Lumafly banned", status: :submitted),
      create_project(user: owner, title: "Lumafly deleted", status: :submitted).tap { _1.update!(deleted_at: Time.current) }
    ]
    excluded_devlogs = excluded.map { |project| devlog_on(project, "Lumafly notes on #{project.title}") }
    hidden_owner.update_column(:suspended_at, Time.current)
    banned_owner.update_column(:hackatime_trust_level, User::HACKATIME_BANNED_LEVEL)
    rejected = devlog_on(shown, "Lumafly rejected entry").tap { _1.update_column(:status, Devlog.statuses[:rejected]) }

    get people_search_path(q: "lumafly")
    assert_response :success

    File.write(Rails.root.join("tmp/screenshots/people_search_lumafly.html"), response.body)

    rows = css_select(".palette__row").to_h { |row| [ row["href"], row.css(".chip").text == "Draft" ] }
    assert_equal({ project_path(draft) => true, project_path(shown) => false,
                   devlog_link_path(draft_devlog) => true, devlog_link_path(devlog) => false }, rows)
    (excluded.map(&:title) + excluded_devlogs.map(&:body) + [ rejected.body ]).each do |text|
      assert_no_match text, response.body
    end
  end

  test "escapes wildcards and ignores short queries" do
    create_user(username: "lace")
    create_project(title: "Moss shield", status: :submitted)

    get people_search_path(q: "%a")
    assert_select ".palette__row", 0

    get people_search_path(q: "_ss")
    assert_select ".palette__row", 0

    get people_search_path(q: "l")
    assert_response :no_content
  end

  test "signed-out visitors are sent away" do
    reset!

    get people_search_path(q: "seeker")
    assert_redirected_to root_path
  end
end
