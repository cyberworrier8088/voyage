# frozen_string_literal: true

require "test_helper"

class Ui::InputComponentTest < ViewComponent::TestCase
  Thing = Struct.new(:title, :kind, :public, keyword_init: true) do
    include ActiveModel::Conversion
    extend ActiveModel::Naming

    def persisted? = false
  end

  def builder
    ActionView::Helpers::FormBuilder.new(:thing, Thing.new(title: "Lantern", kind: "b", public: true),
                                         vc_test_controller.view_context, {})
  end

  test "a bare field is a styled text input" do
    render_inline(Ui::InputComponent.new(name: :q, value: "lamp", placeholder: "Search"))

    assert_selector "input.field[type=text][name=q][value=lamp][placeholder=Search]"
  end

  test "text areas, selects and files pick the matching tag helper" do
    render_inline(Ui::InputComponent.new(name: :body, as: :text_area, value: "hi", rows: 2))
    assert_selector "textarea.field[name=body][rows='2']", text: "hi"

    render_inline(Ui::InputComponent.new(name: :kind, as: :select, choices: [ [ "A", "a" ], [ "B", "b" ] ],
                                         selected: "b", include_blank: "Pick"))
    assert_selector "select.field[name=kind] option[value='']", text: "Pick"
    assert_selector "select.field[name=kind] option[value='']", count: 1
    assert_selector "select.field option[value=b][selected]"

    render_inline(Ui::InputComponent.new(name: :file, as: :file_field))
    assert_selector "input.field.field--file[type=file][name=file]"
  end

  test "checkboxes and radios are ticks" do
    render_inline(Ui::InputComponent.new(name: :terms, as: :check_box, value: "1", checked: true))
    assert_selector "input.tick[type=checkbox][name=terms][value='1'][checked]"

    render_inline(Ui::InputComponent.new(name: :side, as: :radio_button, value: "npc"))
    assert_selector "input.tick[type=radio][name=side][value=npc]"
    assert_no_selector "input[checked]"
  end

  test "with a form builder it renders the builder's control" do
    render_inline(Ui::InputComponent.new(form: builder, name: :title, placeholder: "Name"))
    assert_selector "input.field[type=text][name='thing[title]'][value=Lantern][placeholder=Name]"

    render_inline(Ui::InputComponent.new(form: builder, name: :kind, as: :select,
                                         choices: [ [ "A", "a" ], [ "B", "b" ] ]))
    assert_selector "select.field[name='thing[kind]'] option[value=b][selected]"

    render_inline(Ui::InputComponent.new(form: builder, name: :public, as: :check_box))
    assert_selector "input.tick[type=checkbox][name='thing[public]'][checked]"
  end

  test "invalid fields are marked, and the html form attribute reaches the control" do
    render_inline(Ui::InputComponent.new(name: :q, invalid: true, html_form: "outer"))

    assert_selector "input.field.field--invalid[form=outer]"
  end

  test "an unknown kind is a text field" do
    render_inline(Ui::InputComponent.new(name: :q, as: :hologram))

    assert_selector "input.field[type=text][name=q]"
  end
end
