# frozen_string_literal: true

require "test_helper"

class DialogueTest < ActiveSupport::TestCase
  def script = Dialogue.scenario("rehearsal")

  test "a scenario is found by filename, wherever the paths point" do
    assert_equal "A rehearsal", script.title
    assert_includes Dialogue.scenarios, "rehearsal"
    assert_includes Dialogue.scenarios, "onboarding"
  end

  test "a name no file uses is an error rather than a blank" do
    assert_raises(Dialogue::MissingKey) { Dialogue.scenario("nowhere") }
    assert_raises(Dialogue::MissingKey) { script.scene("intermission") }
    assert_raises(Dialogue::MissingKey) { script.character(:nobody) }
    assert_raises(Dialogue::MissingKey) { script.background_url("cellar") }
  end

  test "the cast comes off the page with their faces and their sides" do
    keeper = script.character(:keeper)

    assert_equal "The Keeper", keeper.name
    assert_equal "/portraits/aldren.png", keeper.portrait
    assert_equal :npc, keeper.side
    assert_equal "The Keeper, waiting", keeper.alt
  end

  test "an unknown side is the npc, and a character with no alt is silent art" do
    assert_equal :npc, script.character(:ghost).side
    assert_equal "", script.character(:you).alt
  end

  test "a scene knows where it happens and who says what" do
    scene = script.scene("meeting")
    lines = scene.lines(name: "Bramwyn")

    assert_equal "/backgrounds/hall.svg", scene.background_url
    assert_equal "left", scene.focus
    assert scene.fade_in?
    assert_equal "talk", scene.ambience
    assert_nil script.scene("silence").focus
    assert_nil script.scene("silence").ambience
    assert_not script.scene("silence").fade_in?
    assert_equal [ "The Keeper", "Someone" ], lines.map { |line| line.speaker.name }
    assert_equal [ :npc, :you ], lines.map(&:side)
    assert_equal "Well met, <strong>Bramwyn</strong>.", lines.first.text
  end

  test "only a line that moves the scene carries a backdrop" do
    lines = script.scene("meeting").lines(name: "x")

    assert_nil lines.first.background_url
    assert_nil lines.first.focus
    assert_nil lines.first.hold_at
    assert_equal "/backgrounds/workbench.svg", lines.second.background_url
    assert_equal "right", lines.second.focus
    assert_equal 0.6, lines.second.hold_at
  end

  test "a line may offer answers of its own, and one without offers none" do
    lines = script.scene("meeting").lines(name: "x")

    assert_equal [ "Am I?", "Hm." ], lines.first.choices.map(&:say)
    assert_empty lines.second.choices
  end

  test "a scene with nothing in it plays as nothing rather than failing" do
    assert_empty script.scene("silence").lines
    assert_empty script.scene("silence").choices
  end

  test "choices carry what you say, what it is answered with, and what it fills in" do
    choice = script.scene("meeting").choices(thing: "a lantern").first

    assert_equal "I brought a lantern.", choice.say
    assert_equal "So you did.", choice.reply
    assert_equal "user_character_class", choice.field
    assert_equal "Maker", choice.value
    assert_nil script.scene("meeting").choices(thing: "x").second.reply
  end

  test "beats and fragments are lines the app reaches for on its own" do
    assert_equal "Hm.", script.beat(:aside, word: "Hm").text
    assert_equal "The Keeper", script.beat(:aside, word: "Hm").speaker.name
    assert_equal "Good.", script.fragment(:verdict, :good)
  end

  test "the script may carry markup, what fills it in may not" do
    line = script.scene("meeting").lines(name: "<script>alert(1)</script>")

    assert_predicate line.first.text, :html_safe?
    assert_includes line.first.text, "<strong>"
    assert_includes line.first.text, "&lt;script&gt;"
  end

  test "a placeholder nobody filled in is an error rather than an empty hole" do
    assert_raises(Dialogue::MissingKey) { script.scene("meeting").lines.first.text }
  end

  test "starring recasts a copy and leaves the original alone" do
    played = script.starring(you: { name: "Bramwyn", portrait: "/portraits/fen.svg" })

    assert_equal "Bramwyn", played.character(:you).name
    assert_equal "/portraits/fen.svg", played.character(:you).portrait
    assert_equal "Someone", script.character(:you).name
  end

  test "recasting with blanks keeps whoever the file said it was" do
    played = script.starring(you: { name: "", portrait: nil })

    assert_equal "Someone", played.character(:you).name
    assert_equal "/portraits/unknown.svg", played.character(:you).portrait
  end
end
