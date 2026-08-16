# frozen_string_literal: true

require "test_helper"

class Ui::SceneComponentTest < ViewComponent::TestCase
  # The stage knows nothing about any particular conversation, so the tests hand
  # it one of the suite's own: config/scenes is the app's business, not this
  # component's.
  def script = Dialogue.scenario("rehearsal")

  def scene(**overrides, &block)
    render_inline(Ui::SceneComponent.new(**stage.merge(overrides)), &block)
  end

  def stage
    { background_url: script.background_url("hall"),
      npc: script.character(:keeper), you: script.character(:you) }
  end

  test "stands both speakers on the backdrop" do
    scene { |s| s.with_line(speaker: "Aldren") { "You came." } }

    assert_selector "img.scene__bg[src='/backgrounds/hall.svg']"
    assert_selector "img.scene__sprite--npc[src='/portraits/aldren.svg'][alt='The Keeper, waiting']"
    assert_selector "img.scene__sprite--you[src='/portraits/unknown.svg'][alt='']"
  end

  # The other end of the Dialogue objects: a scripted scene poured onto the
  # stage, with nobody having written a line of it in a template.
  test "plays a scripted scene, lines and answers alike" do
    scene { |s| s.play script.scene("meeting"), name: "Bramwyn", thing: "a lantern" }

    assert_selector ".scene__line", count: 2
    assert_selector ".scene__line[data-side=npc] .scene__line-body strong", text: "Bramwyn"
    assert_selector ".scene__line[data-side=you][data-background='/backgrounds/workbench.svg']"
    assert_selector ".scene__choices .choice[data-say='I brought a lantern.']", visible: :all
    assert_selector ".choice[data-field=user_character_class][data-value=Wizard]", visible: :all
  end

  # The whole scene, open, before a line of JavaScript runs: the controller is
  # what folds it down to one beat, and a page that arrived without it has to
  # still be readable and still be fillable.
  test "renders every line, unhidden, each labelled with who said it" do
    scene do |s|
      s.with_line(speaker: "Aldren") { "You came." }
      s.with_line(speaker: "Bramwyn", side: :you) { "I did." }
    end

    assert_selector ".scene__line", count: 2
    assert_selector ".scene__line[hidden]", count: 0
    assert_selector ".scene__line[data-side=npc] .scene__line-speaker", text: "Aldren"
    assert_selector ".scene__line[data-side=you] .scene__line-speaker", text: "Bramwyn"
  end

  test "carries the backdrop a beat moves to, as a url the controller can use" do
    scene do |s|
      s.with_line(speaker: "Aldren") { "Here." }
      s.with_line(speaker: "Aldren", background_url: "/backgrounds/workbench.svg") { "And here." }
    end

    assert_selector ".scene__line[data-background='/backgrounds/workbench.svg']"
    assert_selector ".scene__line[data-background]", count: 1
  end

  test "the nameplate opens on whoever speaks first" do
    scene do |s|
      s.with_line(speaker: "Bramwyn", side: :you) { "My name is Bramwyn." }
      s.with_line(speaker: "Aldren") { "Well met." }
    end

    assert_selector ".scene__name", text: "Bramwyn"
  end

  # Anything that is not `:you` is Aldren. A typo in a step template should put
  # the line on his side of the room rather than inventing a third speaker.
  test "an unknown side is the npc" do
    scene { |s| s.with_line(speaker: "Aldren", side: :nobody) { "Hm." } }

    assert_selector ".scene__line[data-side=npc]"
  end

  test "the panel holds what the server refused, the form, and the dice, in that order" do
    scene do |s|
      s.with_line(speaker: "Aldren") { "Well?" }
      s.with_alert { "Name can't be blank" }
      s.with_prompt { "the form" }
      s.with_aside { "the dice" }
    end

    assert_selector ".scene__modal .scene__modal-inner"
    text = page.find(".scene__modal-inner").text

    assert_operator text.index("Name can't be blank"), :<, text.index("the form")
    assert_operator text.index("the form"), :<, text.index("the dice")
  end

  # A beat with nothing to fill in is pure talk, and an empty chamfered box
  # floating over the scene is worse than no box.
  test "no panel when the scene is not asking for anything" do
    scene { |s| s.with_line(speaker: "Aldren") { "Think on it." } }

    assert_no_selector ".scene__modal", visible: :all
  end

  test "the open flag is handed to the controller" do
    scene(open: true) { |s| s.with_line(speaker: "Aldren") { "Again, then." } }

    assert_selector ".scene[data-controller=scene][data-scene-open-value=true]"
  end
end
