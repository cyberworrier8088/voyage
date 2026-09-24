# frozen_string_literal: true

require "test_helper"

class Ui::FlashComponentTest < ViewComponent::TestCase
  def flash(**messages)
    ActionDispatch::Flash::FlashHash.new.tap { |hash| messages.each { |key, value| hash[key] = value } }
  end

  test "rails' flash keys map onto three tones, unknown keys read as info" do
    render_inline(Ui::FlashComponent.new(flash(success: "a", error: "b", warning: "c")))

    assert_selector ".toast--success", text: "a"
    assert_selector ".toast--alert", text: "b"
    assert_selector ".toast--info", text: "c"
  end

  test "a blank message is skipped" do
    render_inline(Ui::FlashComponent.new(flash(notice: "", alert: "Only this")))

    assert_selector ".toast", count: 1
  end
end
