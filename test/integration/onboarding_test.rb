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

  test "a newcomer is held at the way in wherever they try to go" do
    [ projects_path, new_project_path, root_path ].each do |path|
      get path

      assert_redirected_to onboarding_path(step: "character"),
                           "#{path} should have been gated"
    end
  end

  test "the gate follows the step rather than always pointing at the first one" do
    @newcomer.update!(onboarding_step: :abilities)
    get projects_path

    assert_redirected_to onboarding_path(step: "abilities")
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
    get onboarding_path(step: "abilities")

    assert_redirected_to onboarding_path(step: "character")
  end

  # --- The scene -----------------------------------------------------------
  #
  # The way in is played rather than filled in: a backdrop, Aldren standing on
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
                      portrait: "cinder", onboarding_step: :abilities)
    get onboarding_path(step: "abilities")

    assert_select "img.scene__sprite--you[src=?]", Onboarding.portrait_url("cinder")
    assert_select ".scene__line[data-side=you][data-speaker=?]", "Bramwyn"
  end

  test "what you have already told him opens the scene, in the right voices" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", might: 5, craft: 2, wits: 2, spirit: 1,
                      onboarding_step: :abilities)
    get onboarding_path(step: "abilities")

    # Who you are is yours to say; what he made of it is his.
    assert_select ".scene__line[data-side=you]", count: 1
    assert_select ".scene__line[data-side=you]",
                  text: /My name is Bramwyn\. Wizard, out of \w+\./
  end

  # A step opens on the beat directly behind it and no further back. Replaying
  # the whole conversation means introducing yourself again two screens after
  # you did it, which reads as the scene having lost its place.
  test "only the answer just given is replayed" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", might: 5, craft: 2, wits: 2, spirit: 1,
                      onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select ".scene__line[data-side=npc]", text: /Might, then/
    assert_select ".scene__line[data-side=you]", count: 0
  end

  # And the reply is the second scene of one step, so the beat behind it has
  # already been played once.
  test "the reply to the quest replays nothing at all" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", might: 5, craft: 2, wits: 2, spirit: 1,
                      onboarding_step: :first_project)
    create_project(user: @newcomer, title: "Wayward Compass")

    get onboarding_path(step: "first_project")

    assert_select ".scene__line", text: /Wayward Compass/
    assert_select ".scene__line", text: /Might, then/, count: 0
    assert_select ".scene__line[data-side=you]", count: 0
  end

  # He reacts to the shape of the spread and never reads it back: a list of
  # four numbers you just typed in is a receipt, not a reply.
  test "the appraisal of your abilities never quotes the sheet" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", might: 5, craft: 2, wits: 2, spirit: 1,
                      onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    Onboarding::ABILITIES.each do |_, label, _|
      assert_select ".scene__line", text: /#{label} \d/, count: 0
    end
  end

  test "an even spread reads as a bit of everything rather than as a leader" do
    @newcomer.update!(character_name: "Bramwyn", character_class: "Wizard",
                      portrait: "cinder", might: 3, craft: 3, wits: 2, spirit: 2,
                      onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select ".scene__line[data-side=npc]", text: /a bit of everything/i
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

  test "a completed character advances to the abilities step" do
    patch onboarding_path(step: "character"), params: { user: {
      character_name: "Bramwyn", character_class: "Wizard", portrait: "cinder"
    } }

    assert_redirected_to onboarding_path(step: "abilities")
    @newcomer.reload

    assert_equal "Bramwyn", @newcomer.character_name
    assert @newcomer.onboarding_abilities?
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

  # --- Step two: the abilities -------------------------------------------

  test "the abilities step offers a key each way and counts the pool down" do
    @newcomer.update!(onboarding_step: :abilities)
    get onboarding_path(step: "abilities")

    assert_select "[data-controller=points][data-points-pool-value=?]",
                  Onboarding::ABILITY_POOL.to_s
    assert_select "[data-points-target=remaining]", text: Onboarding::ABILITY_POOL.to_s

    Onboarding::ABILITY_KEYS.each do |key|
      assert_select "input[type=number][name=?][data-ability=?]", "user[#{key}]", key.to_s
      assert_select "button[data-points-key-param=?][data-points-target=up]", key.to_s
      assert_select "button[data-points-key-param=?][data-points-target=down]", key.to_s
    end
  end

  test "the abilities step advances when the whole pool is spent" do
    @newcomer.update!(onboarding_step: :abilities)

    patch onboarding_path(step: "abilities"),
          params: { user: { might: 5, craft: 2, wits: 2, spirit: 1 } }

    assert_redirected_to onboarding_path(step: "first_project")
    assert @newcomer.reload.onboarding_first_project?
    assert_equal 5, @newcomer.might
  end

  # The counter in the browser is a courtesy. The rule is here, or a character
  # sheet nobody else can beat is one edited form field away.
  test "overspending the pool is refused" do
    @newcomer.update!(onboarding_step: :abilities)

    patch onboarding_path(step: "abilities"),
          params: { user: { might: 5, craft: 5, wits: 5, spirit: 5 } }

    assert_response :unprocessable_content
    assert_select "li", text: /10 too many/
    assert @newcomer.reload.onboarding_abilities?
  end

  test "leaving points unspent is refused, and says how many are left" do
    @newcomer.update!(onboarding_step: :abilities)

    patch onboarding_path(step: "abilities"),
          params: { user: { might: 1, craft: 1, wits: 1, spirit: 1 } }

    assert_response :unprocessable_content
    assert_select "li", text: /6 still to spend/
  end

  # The ceiling is what stops the whole pool going into one ability, and it is
  # the bound the +/- keys enforce in the browser, so it has to hold here too.
  test "a score above the ceiling is refused even when the total is right" do
    @newcomer.update!(onboarding_step: :abilities)

    patch onboarding_path(step: "abilities"),
          params: { user: { might: 7, craft: 1, wits: 1, spirit: 1 } }

    assert_response :unprocessable_content
    assert_select "li", text: /between #{Onboarding::ABILITY_MIN} and #{Onboarding::ABILITY_MAX}/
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

  test "rolled abilities always spend the pool and always fit the bounds" do
    20.times do
      rolled = Onboarding.random_abilities

      assert_equal Onboarding::ABILITY_POOL, rolled.values.sum
      assert rolled.values.all? { |n| n.between?(Onboarding::ABILITY_MIN, Onboarding::ABILITY_MAX) },
             "rolled #{rolled.values.inspect}, which is outside the bounds"
      @newcomer.assign_attributes(rolled)

      assert @newcomer.valid?(:abilities_step), @newcomer.errors.full_messages.to_sentence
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

  # --- Step three: the quest -----------------------------------------------

  # Somebody who has just named a character still does not know what this app
  # wants from them. The letter says "bring me what you have made"; this step is
  # where that becomes a brief.
  test "the last step explains the quest before handing over the form" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_response :success
    # What a project is, why the hours are needed, what it pays, and that none
    # of it is binding. Four things he says on the way to the door, each
    # against its own backdrop.
    assert_select ".scene__line", text: /someone else has to be able to run it/
    assert_select ".scene__line", text: /cannot pay you without proof/
    assert_select ".scene__line", text: /prizes you cannot get anywhere else/
    assert_select ".scene__line", text: /Change your mind as often as you like/
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("workbench")
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("hours")
    assert_select ".scene__line[data-background=?]", Onboarding.script.background_url("reward")
  end

  # The quest is answered on the stage, in the scene's own panel. Being handed
  # off to another page in the middle of a conversation is what this replaced,
  # so the assertion is about where the form posts as much as that it exists.
  test "the last step asks for the work in the scene's own panel" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select ".scene__modal form[action=?]", quest_onboarding_path(step: "first_project") do
      assert_select "input[name=?]", "project[title]"
      assert_select "textarea[name=?]", "project[description]"
      assert_select "input[name=?]", "project[repo_url]"
      assert_select "input[name=?]", "project[demo_url]"
    end
  end

  # "The work" and nothing else. The screenshot and the Hackatime picker are
  # the two things a newcomer cannot possibly have yet, and asking for either
  # of them here is what would send them off to find one.
  test "the last step asks for nothing but the work" do
    @newcomer.update!(onboarding_step: :first_project)
    get onboarding_path(step: "first_project")

    assert_select "input[type=file]", count: 0
    assert_select "[name=?]", "project[hackatime_project_names][]", count: 0
  end

  # The same four fields the submission form renders in its own "The work"
  # panel, from the same partial. The point of extracting it was that the two
  # cannot drift, so the test is that they have not.
  test "the work asked for on the way in is the work asked for ever after" do
    sign_in_as(create_user)
    get new_project_path

    assert_response :success
    %w[title description repo_url demo_url].each do |field|
      assert_select "[name=?]", "project[#{field}]", message: "the form lost #{field}"
    end
  end

  test "answering the quest makes a draft and brings back an answer to it" do
    @newcomer.update!(onboarding_step: :first_project)

    assert_difference "Project.count", 1 do
      post quest_onboarding_path(step: "first_project"), params: { project: {
        title: "Wayward Compass", description: "A pocket cartographer.",
        demo_url: "https://compass.example.com"
      } }
    end

    assert_redirected_to onboarding_path(step: "first_project")
    # Not finished yet: he has something to say about it first, and the step is
    # what holds the participant there to hear it.
    assert @newcomer.reload.onboarding_first_project?

    project = @newcomer.projects.sole

    assert project.draft?
    assert_not project.screenshot.attached?

    get onboarding_path(step: "first_project")

    # By name, and with a remark about what was actually on the table.
    assert_select ".scene__line", text: /Wayward Compass/
    assert_select ".scene__line", text: /watch it run/
    assert_select ".scene__line", text: /I want to see it/
    # And the form is gone: the quest is taken.
    assert_select "form[action=?]", quest_onboarding_path(step: "first_project"), count: 0
  end

  # The screenshot is the one validation the way in stands down, and it stands
  # down for exactly one context. A title is still a title.
  test "a quest with no title is refused, on the stage, with the form still open" do
    @newcomer.update!(onboarding_step: :first_project)

    assert_no_difference "Project.count" do
      post quest_onboarding_path(step: "first_project"),
           params: { project: { title: "", description: "Something." } }
    end

    assert_response :unprocessable_content
    assert_select "li", text: /Title can't be blank/
    # Straight back to the form rather than to the top of a brief already read.
    assert_select ".scene[data-scene-open-value=true]"
    assert @newcomer.reload.onboarding_first_project?
  end

  test "the closing click is what finishes the way in" do
    @newcomer.update!(onboarding_step: :first_project)
    post quest_onboarding_path(step: "first_project"),
         params: { project: { title: "A Thing", description: "It does things." } }

    post finish_onboarding_path(step: "first_project")

    assert @newcomer.reload.onboarded?
    # Onto the home screen and not into the draft: it is the first time they
    # have seen the app, and it is where the walkthrough runs.
    assert_redirected_to overview_path
    assert_predicate @newcomer.projects.sole, :persisted?

    # And the rest of the app opens up.
    get projects_path

    assert_response :success
  end

  # Closing a scene that was never answered would advance the step and leave
  # the participant inside the app with nothing started.
  test "the closing click does nothing without a quest behind it" do
    @newcomer.update!(onboarding_step: :first_project)

    post finish_onboarding_path(step: "first_project")

    assert_redirected_to onboarding_path(step: "first_project")
    assert @newcomer.reload.onboarding_first_project?
  end

  # A double submit, or the same scene open in two tabs. The second one must
  # not quietly make a second project.
  test "answering the quest twice makes one project" do
    @newcomer.update!(onboarding_step: :first_project)
    2.times do
      post quest_onboarding_path(step: "first_project"),
           params: { project: { title: "A Thing", description: "It does things." } }
    end

    assert_equal 1, @newcomer.projects.count
  end

  # The gate has no openings in it any more: the last step makes its own draft,
  # so the submissions controller stays shut until the way in is done.
  test "the last step does not open the rest of the app" do
    @newcomer.update!(onboarding_step: :first_project)
    project = create_project(user: @newcomer)

    get project_path(project)

    assert_redirected_to onboarding_path(step: "first_project")
  end

  test "finishing does not run twice and cannot walk past the end" do
    @newcomer.update!(onboarding_step: :done)
    @newcomer.advance_onboarding!

    assert @newcomer.reload.onboarded?
  end
end
