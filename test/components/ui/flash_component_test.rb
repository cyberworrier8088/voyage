# frozen_string_literal: true

require "test_helper"

class Ui::FlashComponentTest < ViewComponent::TestCase
  def flash(**messages)
    ActionDispatch::Flash::FlashHash.new.tap { |hash| messages.each { |key, value| hash[key] = value } }
  end

  test "renders nothing with no messages" do
    render_inline(Ui::FlashComponent.new(flash))

    assert_no_selector ".toast-stack"
  end

  test "each message is a toast in a live stack with a dismiss control" do
    render_inline(Ui::FlashComponent.new(flash(notice: "Saved", alert: "Nope")))

    assert_selector ".toast-stack[role=status][aria-live=polite] .toast", count: 2
    assert_selector ".toast.toast--alert[role=alert]", count: 1
    assert_no_selector ".toast.toast--success[role=alert]"
    assert_selector ".toast.toast--success.parchment[data-controller=toast] .toast__text", text: "Saved"
    assert_selector ".toast.toast--alert .toast__text", text: "Nope"
    assert_selector ".toast button.toast__dismiss[data-action='toast#dismiss'][aria-label='Dismiss notification']",
                    count: 2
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

  test "a toast can be rendered on its own without a dismiss control" do
    render_inline(Ui::ToastComponent.new("Coins landed", tone: :success, dismissible: false))

    assert_selector ".toast.toast--success .toast__glyph[aria-hidden=true] svg.icon"
    assert_no_selector ".toast__dismiss"
  end
end
