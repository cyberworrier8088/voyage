# frozen_string_literal: true

require "test_helper"

class OnboardingTest < ActionDispatch::IntegrationTest
  setup do
    @newcomer = create_newcomer
    sign_in_as(@newcomer)
  end

  test "a newcomer is held at onboarding wherever they try to go" do
    [ projects_path, new_project_path, root_path ].each do |path|
      get path

      assert_redirected_to onboarding_path(step: "character"),
                           "#{path} should have been gated"
    end
  end

  test "the gate follows the step rather than always pointing at the first one" do
    @newcomer.update!(onboarding_step: :first_project)
    get projects_path

    assert_redirected_to onboarding_path(step: "first_project")
  end

  test "signing out works from inside the flow" do
    delete sign_out_path

    assert_redirected_to root_path
    get projects_path

    assert_redirected_to root_path
  end

  test "jumping ahead to a step you have not reached bounces back" do
    get onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "character")
  end

  test "a username or a face cannot be posted past the form that does not offer them" do
    dealt = @newcomer.portrait

    patch onboarding_path(step: "character"), params: { user: {
      username: "bramwyn", experience_level: "experienced", portrait: "quill"
    } }

    @newcomer.reload

    assert_equal dealt, @newcomer.portrait
    assert_nil @newcomer.username
  end

  test "a completed character advances to the quest" do
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }

    assert_redirected_to onboarding_path(step: "first_project")
    @newcomer.reload

    assert_equal "experienced", @newcomer.experience_level
    assert @newcomer.onboarding_first_project?
  end

  test "a character with no class does not advance" do
    patch onboarding_path(step: "character"), params: { user: { experience_level: "" } }

    assert_response :unprocessable_content
    assert @newcomer.reload.onboarding_character?
  end

  test "a class that is not on the list is refused" do
    patch onboarding_path(step: "character"), params: { user: { experience_level: "wizard" } }

    assert_response :unprocessable_content
    assert_nil @newcomer.reload.experience_level
  end

  test "taking the quest asks for a username before anything else" do
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select ".scene__ask form[action=?]", onboarding_path(step: "first_project") do
      assert_select "input[name=?]", "user[username]"
    end
    assert_select "form[action=?]", finish_onboarding_path(step: "first_project"), count: 0
  end

  test "claiming a username keeps them on the quest step, with the closing click next" do
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }

    assert_redirected_to onboarding_path(step: "first_project")
    @newcomer.reload

    assert_equal "bramwyn", @newcomer.username
    assert @newcomer.onboarding_first_project?

    get onboarding_path(step: "first_project")

    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
    assert_select "input[name=?]", "user[username]", count: 0
  end

  test "a username somebody else holds is refused at the quest" do
    create_user(username: "hornet")
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    patch onboarding_path(step: "first_project"), params: { user: { username: "hornet" } }

    assert_response :unprocessable_content
    assert_nil @newcomer.reload.username
  end

  test "onboarding asks for no project at all" do
    @newcomer.update!(onboarding_step: :first_project)

    assert_no_difference "Project.count" do
      get onboarding_path(step: "first_project")
      post accept_onboarding_path(step: "first_project")
    end

    assert_select "input[name=?]", "project[title]", count: 0
    assert_select "input[type=file]", count: 0
  end

  test "taking the quest holds them for the last beat rather than finishing" do
    @newcomer.update!(onboarding_step: :first_project, username: "bramwyn")

    post accept_onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "first_project")
    assert @newcomer.reload.onboarding_first_project?

    get onboarding_path(step: "first_project")

    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
    assert_select "form[action=?]", accept_onboarding_path(step: "first_project"), count: 0
  end

  test "the closing click is what finishes onboarding" do
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert @newcomer.reload.onboarded?
    assert_redirected_to new_project_path

    get projects_path

    assert_response :success
  end

  test "the closing click does nothing without a yes behind it" do
    @newcomer.update!(onboarding_step: :first_project)

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "first_project")
    assert @newcomer.reload.onboarding_first_project?
  end

  test "the last step does not open the rest of the app" do
    @newcomer.update!(onboarding_step: :first_project)
    project = create_project(user: @newcomer)

    get project_path(project)

    assert_redirected_to onboarding_path(step: "first_project")
  end

  test "a stranger can walk in and be talked to" do
    delete sign_out_path
    get onboarding_path(step: "character")

    assert_response :success
    assert_select ".scene__line[data-side=npc]"
    assert_select "form[action=?]", onboarding_path(step: "character")
  end

  test "what a stranger says is held in the session and not in the database" do
    delete sign_out_path

    assert_no_difference "User.count" do
      patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    end

    assert_redirected_to onboarding_path(step: "first_project")

    assert_equal "experienced", session[Onboarding::Applicant::KEY]["experience_level"]

    get onboarding_path(step: "first_project")

    assert_response :success
  end

  test "a stranger is refused the same answers a signed-in newcomer is" do
    delete sign_out_path

    patch onboarding_path(step: "character"), params: { user: { experience_level: "wizard" } }

    assert_response :unprocessable_content
    get onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "character")
  end

  test "taking the quest asks a stranger for a username, then for the account" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }

    assert_no_difference "User.count" do
      post accept_onboarding_path(step: "first_project")
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_response :success
    assert_select ".scene__ask input[name=?]", "user[username]"
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 0

    assert_no_difference "User.count" do
      patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select ".scene__line[data-side=npc]", text: /Hack Club Auth/
    assert_select ".scene__ask form[action=?]", auth_request_path(provider: "hack_club")
    assert_select "input[name=?]", "user[username]", count: 0
    assert_select "form[action=?]", finish_onboarding_path(step: "first_project"), count: 0
  end

  test "a stranger gets a random avatar at the username step, can edit it, and it saves with the account" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")
    assert_select ".scene__ask .claim-avatar__button"
    dealt = session[Onboarding::Applicant::KEY]["avatar"]
    assert_equal Avatar.normalize(dealt), dealt
    assert_select ".scene__ask form #avatar-dialog #avatar-left_eye-#{dealt['left_eye']}[checked]"

    get onboarding_path(step: "first_project")
    assert_equal dealt, session[Onboarding::Applicant::KEY]["avatar"], "the dealt avatar changed between visits"

    create_user(username: "hornet")
    patch onboarding_path(step: "first_project"),
          params: { user: { username: "hornet" }, avatar: dealt.merge("left_eye" => "3", "body_color" => "6fbe55") }
    assert_response :unprocessable_content
    assert_equal "3", session[Onboarding::Applicant::KEY]["avatar"]["left_eye"], "the picks were lost with the refused username"
    get onboarding_path(step: "first_project")
    assert_select "#avatar-left_eye-3[checked]"

    assert_no_difference "User.count" do
      patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" }, avatar: { left_eye: "3", body_color: "6fbe55" } }
    end
    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"

    user = User.find_by(hca_id: "ident!stranger")
    assert_equal "bramwyn", user.username
    assert_equal "3", user.avatar_parts["left_eye"]
    assert_equal "6fbe55", user.avatar_parts["body_color"]
    assert_predicate user.avatar, :attached?
  end

  test "a stranger cannot claim a username somebody else holds" do
    create_user(username: "hornet")
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")

    patch onboarding_path(step: "first_project"), params: { user: { username: "hornet" } }

    assert_response :unprocessable_content
    get onboarding_path(step: "first_project")

    assert_select ".scene__ask input[name=?]", "user[username]"
  end

  test "finishing without an account is refused outright" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")
    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to root_path
  end

  test "the answers land on the account that comes back from the handshake" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")
    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }

    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"

    user = User.find_by(hca_id: "ident!stranger")

    assert_equal "bramwyn", user.username
    assert_equal "experienced", user.experience_level
    assert_predicate user, :onboarding_first_project?
    assert_redirected_to onboarding_path(step: "first_project")
    follow_redirect!

    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
  end

  test "a stale way in cannot overwrite an account that already has a sheet" do
    established = create_user(username: "hornet", experience_level: "beginner")
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")
    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }

    sign_in_as(established)

    assert_equal "hornet", established.reload.username
  end

  test "finishing does not run twice and cannot walk past the end" do
    @newcomer.update!(onboarding_step: :done)
    @newcomer.advance_onboarding!

    assert @newcomer.reload.onboarded?
  end
end
