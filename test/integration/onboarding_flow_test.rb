# frozen_string_literal: true

require "test_helper"

class OnboardingFlowTest < ActionDispatch::IntegrationTest
  SAVED = Rails.root.join("tmp/screenshots/onboarding-flow")

  test "after the tutorial the next step is the first project, and Hackatime comes after it" do
    user = create_user(tour_seen_at: nil)
    create_tutorial_project(user)
    sign_in_as(user)

    get overview_path
    assert_select ".next-step a[href=?]", new_project_path
    assert_select ".next-step", text: /Connect Hackatime/, count: 0
    save "next-step-first-project"

    create_project(user: user, title: "Lantern")
    get overview_path
    assert_select ".next-step form[action=?] button", "/auth/hackatime?back=1", text: "Connect Hackatime"
  end

  test "a member with no idea picks from starters chosen by their experience answer" do
    sign_in_as(first_timer(experience_level: "beginner"))

    get new_project_path(idea: "no")
    beginner = Onboarding::STARTERS.fetch("beginner")
    assert_select "#idea-gate a.starter", count: 3
    beginner.each { |starter| assert_select "#idea-gate a.starter[href=?]", starter_path(starter), text: /#{starter[:title]}/ }
    save "starters-beginner"

    get starter_path(beginner.second)
    assert_select "dialog#idea-gate", count: 0
    assert_select "input[name=?][value=?]", "project[title]", beginner.second[:title]
    assert_select "textarea[name=?]", "project[description]", text: beginner.second[:description]
    # A draft typed on the blank form is stored under another key, so it can't replace the starter's text.
    assert_select "form[data-draft-keeper-key-value=?]", "voyage:new-project:#{beginner.second[:key]}"
    save "starter-prefilled"

    post projects_path, params: { starter: beginner.second[:key], project: { title: "", description: "Mine." } }
    assert_response :unprocessable_content
    assert_select "form[data-draft-keeper-key-value=?]", "voyage:new-project:#{beginner.second[:key]}"
  end

  test "an experienced member gets the experienced starters, and an unsure one the beginner starters" do
    sign_in_as(first_timer(experience_level: "experienced"))
    get new_project_path(idea: "no")
    Onboarding::STARTERS.fetch("experienced").each { |starter| assert_select "a.starter[href=?]", starter_path(starter) }

    sign_in_as(first_timer(experience_level: "unsure"))
    get new_project_path(idea: "no")
    assert_select "a.starter[href=?]", starter_path(Onboarding::STARTERS.fetch("beginner").first)
  end

  test "a starter from another list or a made-up one leaves the form empty" do
    sign_in_as(first_timer(experience_level: "beginner"))

    get new_project_path(idea: "no", ack: "1", starter: "game_engine")
    assert_response :success
    assert_select "input[name=?]", "project[title]" do |inputs|
      assert_nil inputs.first["value"].presence
    end
  end

  test "a malformed email comes back in the field with the error next to it" do
    post start_onboarding_path, params: { email: "nova@" }
    assert_redirected_to root_path
    follow_redirect!

    assert_select "form.landing-ticket", minimum: 1 do
      assert_select "input[name=email][value=?][aria-invalid=true][aria-describedby]", "nova@"
      assert_select ".field-note--required", text: /email/i
    end
    assert_select ".toast", count: 0
    save "email-error"
  end

  test "the questions on the front page link the guides" do
    get root_path

    assert_select ".landing-faq a[href=?]", docs_path
  end

  private

  def first_timer(**attrs)
    create_user(tour_seen_at: nil, **attrs).tap { |user| create_tutorial_project(user) }
  end

  def starter_path(starter) = new_project_path(idea: "no", ack: "1", starter: starter[:key])

  def save(name)
    FileUtils.mkdir_p(SAVED)
    File.write(SAVED.join("#{name}.html"), response.body)
  end
end
