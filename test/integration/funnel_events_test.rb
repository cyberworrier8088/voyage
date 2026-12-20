# frozen_string_literal: true

require "test_helper"

class FunnelEventsTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user(experience_level: "beginner")
    create_tutorial_project(@member)
  end

  test "the first project page records each step a member reaches, once" do
    sign_in_as(@member)

    2.times { get new_project_path }
    assert_equal %w[first_project_question_shown], keys

    get new_project_path(idea: "no")
    get new_project_path(idea: "no", ack: "1", starter: "quiz_game")
    assert_equal %w[first_project_form_shown first_project_idea_no first_project_question_shown first_project_starter_picked], keys
    assert_equal({ "starter" => "quiz_game" }, @member.funnel_events.find_by(key: "first_project_starter_picked").data)

    get new_project_path(idea: "yes")
    post projects_path, params: { project: { title: "" } }
    assert_response :unprocessable_content
    save_body("invalid_first_project")

    assert_equal FunnelEvent::KEYS.sort, keys
    assert_equal FunnelEvent::KEYS.size, FunnelEvent.count
  end

  test "the tutorial and later projects record nothing" do
    sign_in_as(create_user(tour_seen_at: nil))
    get new_project_path
    assert_select "h1", text: "Tutorial"
    post projects_path, params: { project: { title: "" } }

    create_project(user: @member)
    sign_in_as(@member)
    get new_project_path
    post projects_path, params: { project: { title: "" } }

    assert_equal 0, FunnelEvent.count
  end

  test "an admin viewing as a member records nothing" do
    sign_in_as(create_user(admin: true))
    post admin_user_impersonation_path(@member)

    get new_project_path(idea: "yes")
    assert_response :success

    assert_equal 0, FunnelEvent.count
  end

  private

  def keys = @member.funnel_events.pluck(:key).sort

  def save_body(name)
    dir = Rails.root.join("tmp/screenshots")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("funnel_events_#{name}.html"), response.body)
  end
end
