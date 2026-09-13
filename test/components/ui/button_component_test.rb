# frozen_string_literal: true

require "test_helper"

class Ui::ButtonComponentTest < ViewComponent::TestCase
  test "renders a key with the press controller on it" do
    render_inline(Ui::ButtonComponent.new(:primary, label: "Go"))

    assert_selector "button.key.key--primary.key--md[type=button][data-controller='press']", text: "Go"
  end

  test "renders a link when given an href and a form when given a method" do
    render_inline(Ui::ButtonComponent.new(:secondary, label: "Open", href: "/x"))
    assert_selector "a.key.key--secondary[href='/x'][data-controller='press']", text: "Open"

    render_inline(Ui::ButtonComponent.new(:danger, label: "Remove", href: "/x", method: :delete))
    assert_selector "form[action='/x'] input[name=_method][value=delete]", visible: :all
    assert_selector "form button.key.key--danger", text: "Remove"
  end

  test "falls back to the primary variant and medium size for unknown values" do
    render_inline(Ui::ButtonComponent.new(:mystery, label: "?", size: :huge))

    assert_selector "button.key--primary.key--md"
    assert_no_selector ".key--mystery"
  end

  test "small and icon sizes carry the tap target, full width fills the row" do
    render_inline(Ui::ButtonComponent.new(:ghost, label: "×", size: :icon))
    assert_selector "button.key--icon.tap-target"

    render_inline(Ui::ButtonComponent.new(:gold, label: "Wide", full_width: true))
    assert_selector "button.key--block"
  end

  test "a burst tier reaches the press controller and disabled keys say so" do
    render_inline(Ui::ButtonComponent.new(:leaf, label: "Approve", burst: 3, disabled: true))

    assert_selector "button.key--leaf[disabled][data-press-burst-value='3']"
  end

  test "an icon draws before the label, or alone on an icon key" do
    render_inline(Ui::ButtonComponent.new(:primary, label: "Submit", icon: :flag))
    assert_selector "button.key svg.icon.key__icon[aria-hidden=true]"
    assert_selector "button.key", text: "Submit"

    render_inline(Ui::ButtonComponent.new(:ghost, size: :icon, icon: :x_mark, aria: { label: "Close" }))
    assert_selector "button.key.key--icon[aria-label=Close] svg.key__icon"
    assert_no_text "x_mark"
  end

  test "extra classes and data merge with the kit's own" do
    render_inline(Ui::ButtonComponent.new(:sky, label: "Tag", class: "project-ship",
                                          data: { action: "x#open" }))

    assert_selector "button.key.key--sky.project-ship[data-action='x#open'][data-controller='press']"
  end

  test "a tone reaches the press controller and a disabled link is inert" do
    render_inline(Ui::ButtonComponent.new(:leaf, label: "Approve", burst: 3, tone: :green))
    assert_selector "button.key[data-press-burst-value='3'][data-press-tone-value=green]"

    render_inline(Ui::ButtonComponent.new(:ghost, href: "/x", label: "Later", disabled: true))
    assert_selector "a.key[aria-disabled=true]:not([href])", text: "Later"

    render_inline(Ui::ButtonComponent.new(:ghost, href: "/x", method: :delete, label: "Drop", form_id: "f1"))
    assert_selector "form.contents button.key[type=submit]", text: "Drop"

    render_inline(Ui::ButtonComponent.new(:ghost, type: :submit, label: "Save", form_id: "f1"))
    assert_selector "button.key[type=submit][form=f1]", text: "Save"
  end
end
