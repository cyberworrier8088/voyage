# frozen_string_literal: true

require "test_helper"

class Ui::InputComponentTest < ViewComponent::TestCase
  test "invalid fields are marked, and the html form attribute reaches the control" do
    render_inline(Ui::InputComponent.new(name: :q, invalid: true, html_form: "outer"))

    assert_selector "input.field.field--invalid[form=outer]"
  end
end
