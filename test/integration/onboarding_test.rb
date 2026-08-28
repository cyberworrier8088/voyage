# frozen_string_literal: true

require "test_helper"

class OnboardingTest < ActionDispatch::IntegrationTest
  setup do
    @newcomer = create_newcomer
    sign_in_as(@newcomer)
  end

  # Sourced from config/scenes/onboarding.yml; these tests cover the scene
  # mechanics, not the copy.
  def aldren = Onboarding.script.character(:aldren)

  # --- The gate ----------------------------------------------------------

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

  # --- The scene -----------------------------------------------------------
  # These assert the scene framing (backdrop, speaker, lines, form-in-panel),
  # not the copy, which will be rewritten.

  test "every step is played on a stage, with Aldren standing on it" do
    Onboarding::STEPS.each do |step|
      @newcomer.update_column(:onboarding_step, User.onboarding_steps[step])
      get onboarding_path(step: step)

      assert_select ".scene" do
        assert_select "img.scene__bg[src^=?]", "/backgrounds/"
        assert_select "img.scene__sprite--npc[src=?]", aldren.portrait
      end
      assert_select ".scene__line[data-side=npc][data-speaker=?]", aldren.name
    end
  end

  # Everything is server-rendered and open; scene_controller.js just folds it
  # down for click-to-advance. Works without JS.
  test "the whole scene is on the page before any JavaScript runs" do
    get onboarding_path(step: "character")

    assert_select ".scene__line", minimum: 2
    assert_select ".scene__line[hidden]", count: 0
    assert_select ".scene__line .scene__line-speaker", text: /#{aldren.name}/
  end

  # Wiring is by DOM id, which rots silently, so assert against the real
  # field rather than a hardcoded string.
  test "the first step offers you something to say back" do
    get onboarding_path(step: "character")

    assert_select ".scene__choices [role=menu] .choice", count: 4
    assert_select ".choice", text: /I'm unemployed/
    assert_select ".choice[data-field=user_character_class][data-value=Wizard]",
                  text: /I forge things/
    assert_select "input[data-choice-field=user_character_class]", count: Onboarding::CLASS_NAMES.size

    css_select(".choice[data-value]").each do |choice|
      assert_includes Onboarding::CLASS_NAMES, choice["data-value"]
    end
  end

  test "the joke answer fills nothing in" do
    get onboarding_path(step: "character")

    assert_select ".choice[data-field]", count: 3
  end

  test "the answers are hidden until the controller shows them" do
    get onboarding_path(step: "character")

    assert_select ".scene__choices[hidden]"
  end

  test "the answer goes in a panel over the scene" do
    get onboarding_path(step: "character")

    assert_select ".scene__modal .scene__modal-inner" do
      assert_select "form[action=?]", onboarding_path(step: "character")
    end
    assert_select "img.scene__sprite--you[src=?]", Onboarding.script.character(:you).portrait
  end

  test "once you have said who you are, the reply side is you" do
    @newcomer.update!(username: "bramwyn", character_class: "Wizard",
                      portrait: "cinder", onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "img.scene__sprite--you[src=?]", Onboarding.portrait_url("cinder")
    assert_select ".scene__line[data-side=you][data-speaker=?]", "@bramwyn"
  end

  test "what you have already told him opens the scene, in the right voices" do
    @newcomer.update!(username: "bramwyn", character_class: "Wizard",
                      portrait: "cinder", onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    # A step opens only on the beat directly behind it, said once.
    assert_select ".scene__line[data-side=you]", count: 1
    assert_select ".scene__line[data-side=you]",
                  text: /They call me @bramwyn\. I am a Wizard from .+\./
  end

  test "the step you are on is not replayed as something you already said" do
    @newcomer.update!(username: "bramwyn", character_class: "Wizard",
                      portrait: "cinder")
    get onboarding_path(step: "character")

    assert_select ".scene__line[data-side=you]", count: 0
  end

  # --- Step one: the character -------------------------------------------

  # Face is the Slack profile picture now, so no portrait field exists here.
  test "the character step asks for a username and a class, and not a face" do
    get onboarding_path(step: "character")

    assert_response :success
    assert_select "input[name=?]", "user[username]"
    assert_select "input[name=?]", "user[portrait]", count: 0
  end

  test "a face cannot be posted past the form that no longer offers one" do
    dealt = @newcomer.portrait

    patch onboarding_path(step: "character"), params: { user: {
      username: "bramwyn", character_class: "Wizard", portrait: "quill"
    } }

    assert_equal dealt, @newcomer.reload.portrait
  end

  test "a completed character advances to the quest" do
    patch onboarding_path(step: "character"), params: { user: {
      username: "bramwyn", character_class: "Wizard", portrait: "cinder"
    } }

    assert_redirected_to onboarding_path(step: "first_project")
    @newcomer.reload

    assert_equal "bramwyn", @newcomer.username
    assert @newcomer.onboarding_first_project?
  end

  test "a character with no username does not advance" do
    patch onboarding_path(step: "character"), params: { user: {
      username: "", character_class: "Wizard", portrait: "cinder"
    } }

    assert_response :unprocessable_content
    assert @newcomer.reload.onboarding_character?
  end

  # Covers posting past the select, not a form mistake (it only offers real classes).
  test "a class that is not on the list is refused" do
    patch onboarding_path(step: "character"), params: { user: {
      username: "bramwyn", character_class: "Dragon", portrait: "cinder"
    } }

    assert_response :unprocessable_content
    assert_nil @newcomer.reload.character_class
  end

  # --- Step two: the offer -------------------------------------------------

  test "the last step explains the quest before asking for an answer" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_response :success
    # What a project is, why hours are needed, what it pays, then the ask —
    # each line against its own backdrop.
    assert_select ".scene__line", text: /build one project/
    assert_select ".scene__line", text: /I need to see your hours/
    assert_select ".scene__line", text: /earn coins for prizes/
    assert_select ".scene__line", text: /Will you take it\?/
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("workbench")
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("hours")
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("reward")
  end

  test "the offer has two answers to it" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "form[action=?]", accept_onboarding_path(step: "first_project")
    assert_select "a[href=?]", onboarding_path(step: "first_project", say: "nervous")
  end

  test "saying you are nervous is answered rather than pushed past" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project", say: "nervous")

    assert_response :success
    assert_select ".scene__line", text: /ask/i
    assert_select ".scene__line", text: /Slack/
    # Offer stays on the table, no second link back to the same reassurance.
    assert_select "form[action=?]", accept_onboarding_path(step: "first_project")
    assert_select "a[href=?]", onboarding_path(step: "first_project", say: "nervous"), count: 0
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
    @newcomer.update!(onboarding_step: :first_project)

    post accept_onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "first_project")
    assert @newcomer.reload.onboarding_first_project?

    get onboarding_path(step: "first_project")

    assert_select ".scene__line", text: /show you around once you are set up/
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

  # --- Without an account --------------------------------------------------
  # The whole flow runs for a signed-out visitor; the only block is at
  # "finish", where there needs to be an account to finish onto.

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
      patch onboarding_path(step: "character"),
            params: { user: { username: "bramwyn", character_class: "Wizard" } }
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select ".scene__line[data-side=you]", text: /They call me @bramwyn\. I am a Wizard from .+\./
  end

  test "a stranger is refused the same answers a signed-in newcomer is" do
    delete sign_out_path

    patch onboarding_path(step: "character"),
          params: { user: { username: "", character_class: "Dragon" } }

    assert_response :unprocessable_content
    get onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "character")
  end

  test "taking the quest is where the account is asked for" do
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { username: "bramwyn", character_class: "Wizard" } }

    assert_no_difference "User.count" do
      post accept_onboarding_path(step: "first_project")
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_response :success
    assert_select "form[action=?]", auth_request_path(provider: "hack_club")
    assert_select "form[action=?]", finish_onboarding_path(step: "first_project"), count: 0
  end

  test "finishing without an account is refused outright" do
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { username: "bramwyn", character_class: "Wizard" } }
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to root_path
  end

  test "the answers land on the account that comes back from the handshake" do
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { username: "bramwyn", character_class: "Wizard" } }
    post accept_onboarding_path(step: "first_project")

    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"

    user = User.find_by(hca_id: "ident!stranger")

    assert_equal "bramwyn", user.username
    assert_equal "Wizard", user.character_class
    assert_predicate user, :onboarding_first_project?
    assert_redirected_to onboarding_path(step: "first_project")
    follow_redirect!

    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
  end

  test "a stale way in cannot overwrite an account that already has a sheet" do
    established = create_user(username: "hornet", character_class: "Ranger")
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { username: "bramwyn", character_class: "Wizard" } }

    sign_in_as(established)

    assert_equal "hornet", established.reload.username
  end

  test "finishing does not run twice and cannot walk past the end" do
    @newcomer.update!(onboarding_step: :done)
    @newcomer.advance_onboarding!

    assert @newcomer.reload.onboarded?
  end
end
