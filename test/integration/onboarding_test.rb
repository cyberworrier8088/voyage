# frozen_string_literal: true

require "test_helper"

class OnboardingTest < ActionDispatch::IntegrationTest
  setup do
    @newcomer = create_newcomer
    sign_in_as(@newcomer)
  end

  # Who is on the far side of the conversation, asked of the script rather than
  # spelled out here: the words are in config/scenes/onboarding.yml and these
  # tests are about the scene, not the copy.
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

  # Being stuck in a flow you do not want is not a reason to have to clear
  # cookies.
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
  #
  # Onboarding is played rather than filled in: a backdrop, Aldren standing on
  # it, his lines one at a time in the box along the bottom, and the form in a
  # panel over the top of it when he wants an answer. These pin the framing
  # rather than the copy. The words will be rewritten, but if a step stops
  # naming who is talking it has stopped being a scene and gone back to being a
  # form.

  test "every step is played on a stage, with Aldren standing on it" do
    Onboarding::STEPS.each do |step|
      @newcomer.update_column(:onboarding_step, User.onboarding_steps[step])
      get onboarding_path(step: step)

      assert_select ".scene" do
        assert_select "img.scene__bg[src^=?]", "/backgrounds/"
        assert_select "img.scene__sprite--npc[src=?]", aldren.portrait
      end
      # His lines, in his voice, labelled with his name. Every step opens on
      # him talking rather than on a heading about him.
      assert_select ".scene__line[data-side=npc][data-speaker=?]", aldren.name
    end
  end

  # Server-rendered and open, every line and the form both: the click-to-advance
  # is `scene_controller.js` folding this down, and with it dead the whole scene
  # is still readable and the form is still fillable.
  test "the whole scene is on the page before any JavaScript runs" do
    get onboarding_path(step: "character")

    assert_select ".scene__line", minimum: 2
    assert_select ".scene__line[hidden]", count: 0
    assert_select ".scene__line .scene__line-speaker", text: /#{aldren.name}/
  end

  # Four things you might say, the last of them a joke, each one wired to the
  # part of the form it answers. The wiring is a DOM id, which is exactly the
  # kind of thing that rots silently, so it is asserted against the real field
  # rather than against a string.
  test "the first step offers you something to say back" do
    get onboarding_path(step: "character")

    assert_select ".scene__choices [role=menu] .choice", count: 4
    assert_select ".choice", text: /I'm unemployed/
    assert_select ".choice[data-field=user_character_class][data-value=Wizard]",
                  text: /I forge things/
    assert_select "select#user_character_class"

    # Every class a choice claims to set has to be one the form would accept.
    css_select(".choice[data-value]").each do |choice|
      assert_includes Onboarding::CLASS_NAMES, choice["data-value"]
    end
  end

  # The joke has no class behind it, and should not quietly pick one.
  test "the joke answer fills nothing in" do
    get onboarding_path(step: "character")

    assert_select ".choice[data-field]", count: 3
  end

  test "the answers are hidden until the controller shows them" do
    get onboarding_path(step: "character")

    # `hidden` on the container, and the CSS hides it outright without
    # `scene--js`: picking a line is flavour, and the form is what answers him.
    assert_select ".scene__choices[hidden]"
  end

  test "the answer goes in a panel over the scene" do
    get onboarding_path(step: "character")

    assert_select ".scene__modal .scene__modal-inner" do
      assert_select "form[action=?]", onboarding_path(step: "character")
    end
    # No name and no face yet: this is the step where you get both.
    assert_select "img.scene__sprite--you[src=?]", Onboarding.script.character(:you).portrait
  end

  test "once you have said who you are, the reply side is you" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "img.scene__sprite--you[src=?]", Onboarding.portrait_url("cinder")
    assert_select ".scene__line[data-side=you][data-speaker=?]", "Bramwyn"
  end

  test "what you have already told him opens the scene, in the right voices" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    # Who you are is yours to say, and said once: a step opens on the beat
    # directly behind it and no further back.
    assert_select ".scene__line[data-side=you]", count: 1
    assert_select ".scene__line[data-side=you]",
                  text: /My name is Bramwyn\. Wizard, out of \w+\./
  end

  # Quoting the form directly underneath the form back at you is not memory,
  # it is a bug.
  test "the step you are on is not replayed as something you already said" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder")
    get onboarding_path(step: "character")

    assert_select ".scene__line[data-side=you]", count: 0
  end

  # --- Step one: the character -------------------------------------------

  # A name and a class, and nothing else. The face is the Slack profile
  # picture now, so there is nothing to pick and no field to post past.
  test "the character step asks for a name and a class, and not a face" do
    get onboarding_path(step: "character")

    assert_response :success
    assert_select "select[name=?]", "user[character_class]"
    assert_select "input[name=?]", "user[character_name]"
    assert_select "input[name=?]", "user[portrait]", count: 0
  end

  test "a face cannot be posted past the form that no longer offers one" do
    dealt = @newcomer.portrait

    patch onboarding_path(step: "character"), params: { user: {
      character_name: "Bramwyn", character_class: "Wizard", portrait: "quill"
    } }

    assert_equal dealt, @newcomer.reload.portrait
  end

  # The roll button is a POST and so is a form of its own, which is exactly why
  # it is rendered outside the step's form rather than beside the submit button
  # where it belongs visually. Nested, it would close the step's form and the
  # step's own submit button would stop working, the way the submission form's
  # did. See the matching guard in submissions_test.
  test "no step nests the roll button's form inside the step's own" do
    Onboarding::STEPS.excluding("first_project").each do |step|
      @newcomer.update_column(:onboarding_step, User.onboarding_steps[step])
      get onboarding_path(step: step)

      assert_select "form form", count: 0, message: "the #{step} step nests a form"
      assert_select "form[action=?] button[type=submit]", roll_onboarding_path(step: step)
    end
  end

  test "a completed character advances to the quest" do
    patch onboarding_path(step: "character"), params: { user: {
      character_name: "Bramwyn", character_class: "Wizard", portrait: "cinder"
    } }

    assert_redirected_to onboarding_path(step: "first_project")
    @newcomer.reload

    assert_equal "Bramwyn", @newcomer.character_name
    assert @newcomer.onboarding_first_project?
  end

  test "a character with no name does not advance" do
    patch onboarding_path(step: "character"), params: { user: {
      character_name: "", character_class: "Wizard", portrait: "cinder"
    } }

    assert_response :unprocessable_content
    assert @newcomer.reload.onboarding_character?
  end

  # The select only offers real classes, so this is about someone posting past the
  # form rather than about a mistake in it.
  test "a class that is not on the list is refused" do
    patch onboarding_path(step: "character"), params: { user: {
      character_name: "Bramwyn", character_class: "Dragon", portrait: "cinder"
    } }

    assert_response :unprocessable_content
    assert_nil @newcomer.reload.character_class
  end

  # --- Rolling ------------------------------------------------------------

  test "rolling fills the character step in and stays on it" do
    post roll_onboarding_path(step: "character")

    assert_redirected_to onboarding_path(step: "character")
    @newcomer.reload

    assert @newcomer.character_name.present?
    assert_includes Onboarding::CLASS_NAMES, @newcomer.character_class
    assert_includes Onboarding::PORTRAITS, @newcomer.portrait
    # Rolling is not finishing: it fills the form in, it does not submit it.
    assert @newcomer.onboarding_character?
  end

  # The whole risk of a randomiser is that it invents something the form would
  # refuse, leaving someone stuck on a step they cannot pass.
  test "a rolled character always passes the step it was rolled for" do
    20.times do
      @newcomer.assign_attributes(Onboarding.random_character)

      assert @newcomer.valid?(:character_step), @newcomer.errors.full_messages.to_sentence
    end
  end

  test "the last step has nothing to roll" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "form[action=?]", roll_onboarding_path(step: "first_project"), count: 0

    # And asking for it anyway is a no-op rather than a 500 or a stray write.
    assert_no_changes -> { @newcomer.reload.attributes } do
      post roll_onboarding_path(step: "first_project")
    end

    assert_redirected_to onboarding_path(step: "first_project")
  end

  # --- Step two: the offer -------------------------------------------------

  # Somebody who has just named a character still does not know what this app
  # wants from them. The letter says "bring me what you have made"; this step is
  # where that becomes an offer they can take or turn over.
  test "the last step explains the quest before asking for an answer" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_response :success
    # What a project is, why the hours are needed, what it pays, and then the
    # question. Four things he says on the way to the last step, each against its
    # own backdrop.
    assert_select ".scene__line", text: /build one project/
    assert_select ".scene__line", text: /not take your word on the hours/
    assert_select ".scene__line", text: /prizes you cannot get anywhere else/
    assert_select ".scene__line", text: /Will you take it\?/
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("workbench")
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("hours")
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("reward")
  end

  # Two answers, and the second one is a real answer rather than a smaller yes.
  # A newcomer who is not sure they can build anything is the likeliest person
  # in the room to close the tab, and "yes or nothing" is what makes them.
  test "the offer has two answers to it" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "form[action=?]", accept_onboarding_path(step: "first_project")
    assert_select "a[href=?]", onboarding_path(step: "first_project", say: "nervous")
  end

  # Plain words, no in-world hedging, and the offer of help said out loud.
  test "saying you are nervous is answered rather than pushed past" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project", say: "nervous")

    assert_response :success
    assert_select ".scene__line", text: /ask/i
    assert_select ".scene__line", text: /Slack/
    # And the offer is still on the table, without a second link back to the
    # same reassurance.
    assert_select "form[action=?]", accept_onboarding_path(step: "first_project")
    assert_select "a[href=?]", onboarding_path(step: "first_project", say: "nervous"), count: 0
    assert @newcomer.reload.onboarding_first_project?
  end

  # Nothing is built on onboarding. The first project is made in the app, on
  # the board, with the same form every project after it uses.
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

    # He says he will walk them round, which is the tour, and the closing
    # click is what sends them to it.
    assert_select ".scene__line", text: /walk you round the marchlands/
    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
    assert_select "form[action=?]", accept_onboarding_path(step: "first_project"), count: 0
  end

  test "the closing click is what finishes onboarding" do
    @newcomer.update!(onboarding_step: :first_project)
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert @newcomer.reload.onboarded?
    # Straight at the quest he just handed over, not at a tour of the map.
    assert_redirected_to new_project_path

    get projects_path

    assert_response :success
  end

  # Closing a scene whose offer was never taken would advance the step and
  # leave the participant inside the app having agreed to nothing.
  test "the closing click does nothing without a yes behind it" do
    @newcomer.update!(onboarding_step: :first_project)

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "first_project")
    assert @newcomer.reload.onboarding_first_project?
  end

  # The gate has no openings in it: onboarding builds nothing, so the
  # submissions controller stays shut until it is done.
  test "the last step does not open the rest of the app" do
    @newcomer.update!(onboarding_step: :first_project)
    project = create_project(user: @newcomer)

    get project_path(project)

    assert_redirected_to onboarding_path(step: "first_project")
  end

  # --- Without an account --------------------------------------------------
  #
  # The whole conversation runs for a stranger. Asking a teenager for an
  # account before anybody has told them what this is loses most of them at the
  # last step, so the one block is at the end: taking the quest is a promise to
  # somebody, and there is nobody to promise until there is an account.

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
            params: { user: { character_name: "Bramwyn", character_class: "Wizard" } }
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    # And it is played back to them in their own voice, guild and all, exactly
    # as it would be for somebody signed in.
    assert_select ".scene__line[data-side=you]", text: /My name is Bramwyn\. Wizard, out of \w+\./
  end

  test "a stranger is refused the same answers a signed-in newcomer is" do
    delete sign_out_path

    patch onboarding_path(step: "character"),
          params: { user: { character_name: "", character_class: "Dragon" } }

    assert_response :unprocessable_content
    get onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "character")
  end

  test "taking the quest is where the account is asked for" do
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { character_name: "Bramwyn", character_class: "Wizard" } }

    assert_no_difference "User.count" do
      post accept_onboarding_path(step: "first_project")
    end

    assert_redirected_to onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_response :success
    assert_select "form[action=?]", auth_request_path(provider: "hack_club")
    # Not finished, and no way to finish, until there is somebody to finish.
    assert_select "form[action=?]", finish_onboarding_path(step: "first_project"), count: 0
  end

  test "finishing without an account is refused outright" do
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { character_name: "Bramwyn", character_class: "Wizard" } }
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to root_path
  end

  test "the answers land on the account that comes back from the handshake" do
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { character_name: "Bramwyn", character_class: "Wizard" } }
    post accept_onboarding_path(step: "first_project")

    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"

    user = User.find_by(hca_id: "ident!stranger")

    assert_equal "Bramwyn", user.character_name
    assert_equal "Wizard", user.character_class
    assert_predicate user, :onboarding_first_project?
    # Back to the beat they left on rather than to the start of the scene.
    assert_redirected_to onboarding_path(step: "first_project")
    follow_redirect!

    assert_select "form[action=?]", finish_onboarding_path(step: "first_project")
  end

  # A cookie left over from a conversation somebody walked away from must never
  # rewrite a character sheet that already exists.
  test "a stale way in cannot overwrite an account that already has a sheet" do
    established = create_user(character_name: "Hornet", character_class: "Ranger")
    delete sign_out_path
    patch onboarding_path(step: "character"),
          params: { user: { character_name: "Bramwyn", character_class: "Wizard" } }

    sign_in_as(established)

    assert_equal "Hornet", established.reload.character_name
  end

  test "finishing does not run twice and cannot walk past the end" do
    @newcomer.update!(onboarding_step: :done)
    @newcomer.advance_onboarding!

    assert @newcomer.reload.onboarded?
  end
end
