# frozen_string_literal: true

require "test_helper"

class OnboardingTest < ActionDispatch::IntegrationTest
  setup do
    @newcomer = create_newcomer
    sign_in_as(@newcomer)
  end

  def aldren = Onboarding.script.character(:aldren)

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

  test "an established participant never sees it" do
    sign_in_as(create_user)
    get projects_path

    assert_response :success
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

  test "every step is played on a stage, with Aldren standing on it" do
    Onboarding::STEPS.each do |step|
      @newcomer.update_column(:onboarding_step, User.onboarding_steps[step])
      get onboarding_path(step: step)

      assert_select ".scene" do
        assert_select ".scene__bg[src^=?]", "/backgrounds/"
        assert_select "img.scene__sprite--npc[src=?]", aldren.portrait
      end
      assert_select ".scene__line[data-side=npc][data-speaker=?]", aldren.name
    end
  end

  test "the whole scene is on the page before any JavaScript runs" do
    get onboarding_path(step: "character")

    assert_select ".scene__line", minimum: 2
    assert_select ".scene__line[hidden]", count: 0
    assert_select ".scene__line .scene__line-speaker", text: /#{aldren.name}/
  end

  test "the first step offers you something to say back" do
    get onboarding_path(step: "character")

    assert_select ".scene__choices [role=menu]:not([data-name]) .choice", count: 4
    assert_select "input[data-choice-field=user_character_class]", count: Onboarding::CLASS_NAMES.size

    css_select(".choice[data-value]").each do |choice|
      assert_includes Onboarding::CLASS_NAMES, choice["data-value"]
    end
  end

  test "every answer fills a class in, since the form no longer asks for one" do
    get onboarding_path(step: "character")

    assert_select ".scene__choices [role=menu]:not([data-name]) .choice[data-field]", count: 4
  end

  test "the answers are hidden until the controller shows them" do
    get onboarding_path(step: "character")

    assert_select ".scene__choices[hidden]"
  end

  test "the class form sits inside the dialogue box, not a panel over it" do
    get onboarding_path(step: "character")

    assert_select ".scene__box .scene__ask" do
      assert_select "form[action=?]", onboarding_path(step: "character")
      assert_select "input[data-choice-field=user_character_class]", count: Onboarding::CLASS_NAMES.size
    end
    assert_select ".scene__modal", count: 0
    assert_select "img.scene__sprite--you[src=?]", Onboarding.script.character(:you).portrait
  end

  test "once you have said who you are, the reply side is you" do
    @newcomer.update!(username: "bramwyn", character_class: "Maker",
                      portrait: "cinder", onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "img.scene__sprite--you[src=?]", Onboarding.portrait_url("cinder")
    assert_select ".scene__line[data-side=you][data-speaker=?]", "@bramwyn"
  end

  test "what you have already told him opens the scene, in the right voices" do
    @newcomer.update!(username: "bramwyn", character_class: "Maker",
                      portrait: "cinder", onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select ".scene__lines > .scene__line:first-child[data-side=you]",
                  text: /I'm a Maker from .+\./
  end

  test "the step you are on is not replayed as something you already said" do
    @newcomer.update!(username: "bramwyn", character_class: "Maker",
                      portrait: "cinder")
    get onboarding_path(step: "character")

    assert_select ".scene__line[data-side=you]", text: /I'm a Maker/, count: 0
  end

  test "the character step asks for a class, and not a username or a face" do
    get onboarding_path(step: "character")

    assert_response :success
    assert_select "input[name=?]", "user[character_class]", count: Onboarding::CLASS_NAMES.size
    assert_select "input[name=?]", "user[username]", count: 0
    assert_select "input[name=?]", "user[portrait]", count: 0
  end

  test "a username or a face cannot be posted past the form that does not offer them" do
    dealt = @newcomer.portrait

    patch onboarding_path(step: "character"), params: { user: {
      username: "bramwyn", character_class: "Maker", portrait: "quill"
    } }

    @newcomer.reload

    assert_equal dealt, @newcomer.portrait
    assert_nil @newcomer.username
  end

  test "a completed character advances to the quest" do
    patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }

    assert_redirected_to onboarding_path(step: "first_project")
    @newcomer.reload

    assert_equal "Maker", @newcomer.character_class
    assert @newcomer.onboarding_first_project?
  end

  test "a character with no class does not advance" do
    patch onboarding_path(step: "character"), params: { user: { character_class: "" } }

    assert_response :unprocessable_content
    assert @newcomer.reload.onboarding_character?
  end

  test "a class that is not on the list is refused" do
    patch onboarding_path(step: "character"), params: { user: { character_class: "Dragon" } }

    assert_response :unprocessable_content
    assert_nil @newcomer.reload.character_class
  end

  test "taking the quest asks for a username before anything else" do
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select ".scene__box .scene__ask form[action=?]", onboarding_path(step: "first_project") do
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

  test "the offer has two answers to it" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "form[action=?]", accept_onboarding_path(step: "first_project")
    assert_select "form#waver[action=?][method=get] input[name=say][value=nervous]",
                  onboarding_path(step: "first_project"), visible: :all
    assert_select ".choice[data-submit=accept-quest]"
    assert_select ".choice[data-submit=waver]"
  end

  test "saying you are nervous is answered rather than pushed past" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project", say: "nervous")

    assert_response :success
    assert_select "form[action=?]", accept_onboarding_path(step: "first_project")
    assert_select "form#waver", count: 0
    assert_select ".choice[data-submit=waver]", count: 0
    assert @newcomer.reload.onboarding_first_project?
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
      patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select ".scene__line[data-side=you]", text: /I'm a Maker from .+\./
  end

  test "a stranger is refused the same answers a signed-in newcomer is" do
    delete sign_out_path

    patch onboarding_path(step: "character"), params: { user: { character_class: "Dragon" } }

    assert_response :unprocessable_content
    get onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "character")
  end

  test "taking the quest asks a stranger for a username, then for the account" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }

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

  test "a stranger cannot claim a username somebody else holds" do
    create_user(username: "hornet")
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }
    post accept_onboarding_path(step: "first_project")

    patch onboarding_path(step: "first_project"), params: { user: { username: "hornet" } }

    assert_response :unprocessable_content
    get onboarding_path(step: "first_project")

    assert_select ".scene__ask input[name=?]", "user[username]"
  end

  test "finishing without an account is refused outright" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }
    post accept_onboarding_path(step: "first_project")
    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to root_path
  end

  test "the answers land on the account that comes back from the handshake" do
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }
    post accept_onboarding_path(step: "first_project")
    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }

    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"

    user = User.find_by(hca_id: "ident!stranger")

    assert_equal "bramwyn", user.username
    assert_equal "Maker", user.character_class
    assert_predicate user, :onboarding_first_project?
    assert_redirected_to onboarding_path(step: "first_project")
    follow_redirect!

    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
  end

  test "a stale way in cannot overwrite an account that already has a sheet" do
    established = create_user(username: "hornet", character_class: "Ranger")
    delete sign_out_path
    patch onboarding_path(step: "character"), params: { user: { character_class: "Maker" } }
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
