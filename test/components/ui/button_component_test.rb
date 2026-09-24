# frozen_string_literal: true

require "test_helper"

class Ui::ButtonComponentTest < ViewComponent::TestCase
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
