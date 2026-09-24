# frozen_string_literal: true

require "test_helper"

class DialogueTest < ActiveSupport::TestCase
  def script = Dialogue.scenario("rehearsal")

  test "a name no file uses is an error rather than a blank" do
    assert_raises(Dialogue::MissingKey) { Dialogue.scenario("nowhere") }
    assert_raises(Dialogue::MissingKey) { script.scene("intermission") }
    assert_raises(Dialogue::MissingKey) { script.character(:nobody) }
    assert_raises(Dialogue::MissingKey) { script.background_url("cellar") }
  end

  test "an unknown side is the npc, and a character with no alt is silent art" do
    assert_equal :npc, script.character(:ghost).side
    assert_equal "", script.character(:you).alt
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

  test "a scene with nothing in it plays as nothing rather than failing" do
    assert_empty script.scene("silence").lines
    assert_empty script.scene("silence").choices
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
