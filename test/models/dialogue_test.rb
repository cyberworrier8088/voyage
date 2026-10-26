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

  test "the script may carry markup, what fills it in may not" do
    line = script.scene("meeting").lines(name: "<script>alert(1)</script>")

    assert_predicate line.first.text, :html_safe?
    assert_includes line.first.text, "<strong>"
    assert_includes line.first.text, "&lt;script&gt;"
  end

  test "a placeholder nobody filled in is an error rather than an empty hole" do
    assert_raises(Dialogue::MissingKey) { script.scene("meeting").lines.first.text }
  end
end
