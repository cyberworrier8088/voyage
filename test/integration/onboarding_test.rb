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

  test "jumping ahead to a step you have not reached bounces back" do
    get onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "character")
  end

  test "only the two figures on stage load up front; the rest of the tour figures are lazy" do
    get onboarding_path(step: "character")

    assert_select ".scene__figure:not([hidden])", count: 2
    assert_select ".scene__figure:not([hidden])[loading]", count: 0
    assert_select ".scene__figure[hidden]", minimum: 10
    assert_select ".scene__figure[hidden]:not([loading=lazy])", count: 0
  end

  test "the name is claimed partway through the first scene, and the experience question follows it" do
    get onboarding_path(step: "character")
    assert_select ".scene__ask input[name=?]", "user[username]"
    assert_select "#character", count: 0

    patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }

    assert_redirected_to onboarding_path(step: "character")
    assert_equal "bramwyn", @newcomer.reload.username
    assert_predicate @newcomer, :onboarding_character?

    get onboarding_path(step: "character")
    assert_select "#character input[name=?]", "user[experience_level]", minimum: 1
    assert_select "input[name=?]", "user[username]", count: 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/onboarding-character-after-claim.html"), response.body)
  end

  test "a saved avatar from before the ink colours still shows the username step" do
    @newcomer.update!(avatar_parts: Avatar::DEFAULT.except("face_ink", "arms_ink", "hands_ink"))

    get onboarding_path(step: "character")
    assert_response :success
    assert_select ".scene__ask input[name=?]", "user[username]"
  end

  test "a refused name keeps the name form up" do
    create_user(username: "hornet")

    patch onboarding_path(step: "character"), params: { user: { username: "hornet" } }

    assert_response :unprocessable_content
    assert_select ".scene__ask input[name=?]", "user[username]"
    assert_nil @newcomer.reload.username
  end

  test "a name containing a blocked word is refused at onboarding" do
    patch onboarding_path(step: "character"), params: { user: { username: "f-u-ck" } }

    assert_response :unprocessable_content
    assert_select ".scene__ask input[name=?]", "user[username]"
    assert_nil @newcomer.reload.username
  end

  test "only the field on offer is taken from what is posted" do
    dealt = @newcomer.portrait

    patch onboarding_path(step: "character"), params: { user: {
      username: "bramwyn", experience_level: "experienced", portrait: "quill"
    } }
    @newcomer.reload

    assert_equal "bramwyn", @newcomer.username
    assert_nil @newcomer.experience_level
    assert_equal dealt, @newcomer.portrait

    patch onboarding_path(step: "character"), params: { user: { username: "otherwyn", experience_level: "beginner" } }

    assert_equal "bramwyn", @newcomer.reload.username
    assert_equal "beginner", @newcomer.experience_level
  end

  test "a completed character advances to the quest" do
    @newcomer.update!(username: "bramwyn")
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }

    assert_redirected_to onboarding_path(step: "first_project")
    @newcomer.reload

    assert_equal "experienced", @newcomer.experience_level
    assert @newcomer.onboarding_first_project?
  end

  test "skip tutorial stays on the quest step until the quest is accepted" do
    @newcomer.update!(username: "bramwyn")
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }

    get onboarding_path(step: "first_project")
    assert_select "a.scene-skip", text: "Skip tutorial"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/onboarding-first-project-skip.html"), response.body)

    post accept_onboarding_path(step: "first_project")
    get onboarding_path(step: "first_project")
    assert_select "a.scene-skip", count: 0
  end

  test "a class that is not on the list is refused" do
    @newcomer.update!(username: "bramwyn")
    patch onboarding_path(step: "character"), params: { user: { experience_level: "wizard" } }

    assert_response :unprocessable_content
    assert_nil @newcomer.reload.experience_level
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

  test "the closing click is what finishes onboarding" do
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert @newcomer.reload.onboarded?
    assert @newcomer.onboarded_at
    assert_nil @newcomer.onboarding_skipped_at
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

  test "what a stranger says is held in the session and not in the database" do
    delete sign_out_path

    assert_no_difference "User.count" do
      patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }
      patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    end

    assert_redirected_to onboarding_path(step: "first_project")

    assert_equal "experienced", session[Onboarding::Applicant::KEY]["experience_level"]

    get onboarding_path(step: "first_project")

    assert_response :success
  end

  test "a stranger gets a random avatar at the username step, can edit it, and it saves with the account" do
    delete sign_out_path

    get onboarding_path(step: "character")
    assert_select ".scene__ask .avatar-edit__button"
    dealt = session[Onboarding::Applicant::KEY]["avatar"]
    assert_equal Avatar.normalize(dealt), dealt
    assert_select ".scene__ask form #avatar-dialog #avatar-left_eye-#{dealt['left_eye']}[checked]"

    get onboarding_path(step: "character")
    assert_equal dealt, session[Onboarding::Applicant::KEY]["avatar"], "the dealt avatar changed between visits"

    create_user(username: "hornet")
    patch onboarding_path(step: "character"),
          params: { user: { username: "hornet" }, avatar: dealt.merge("left_eye" => "3", "body_color" => "6fbe55") }
    assert_response :unprocessable_content
    assert_equal "3", session[Onboarding::Applicant::KEY]["avatar"]["left_eye"], "the picks were lost with the refused username"
    get onboarding_path(step: "character")
    assert_select "#avatar-left_eye-3[checked]"

    assert_no_difference "User.count" do
      patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" }, avatar: { left_eye: "3", body_color: "6fbe55" } }
      patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    end
    post accept_onboarding_path(step: "first_project")
    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"

    user = User.find_by(hca_id: "ident!stranger")
    assert_equal "bramwyn", user.username
    assert_equal "3", user.avatar_parts["left_eye"]
    assert_equal "6fbe55", user.avatar_parts["body_color"]
    assert_predicate user.avatar, :attached?
  end

  test "finishing without an account is refused outright" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to root_path
  end

  test "the answers land on the account that comes back from the handshake" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")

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
    patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")

    sign_in_as(established)

    assert_equal "hornet", established.reload.username
  end
end
