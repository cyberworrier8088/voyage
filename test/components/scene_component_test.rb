# frozen_string_literal: true

require "test_helper"

class Ui::SceneComponentTest < ViewComponent::TestCase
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
    assert_selector "img.scene__sprite--npc[src='/portraits/aldren.png'][alt='The Keeper, waiting']"
    assert_selector "img.scene__sprite--you[src='/portraits/unknown.svg'][alt='']"
  end

  test "an mp4 backdrop plays as a muted loop behind its poster, edge-focused" do
    scene(background_url: "/backgrounds/train.mp4", focus: :right) { |s| s.with_line(speaker: "Aldren") { "Hm." } }

    assert_selector ".scene.scene--film[data-focus=right]"
    assert_selector "video.scene__bg[src='/backgrounds/train.mp4'][poster='/backgrounds/train.jpg'][autoplay][muted][loop][playsinline]"
    assert_no_selector "img.scene__bg"
  end

  test "the ambience is handed to the controller by name" do
    scene(ambience: "train") { |s| s.with_line(speaker: "Aldren") { "Hm." } }

    assert_selector ".scene[data-scene-ambience-value=train]"
  end

  test "an image backdrop gets no film bars" do
    scene { |s| s.with_line(speaker: "Aldren") { "Hm." } }

    assert_no_selector ".scene--film"
  end

  test "an unknown focus is dropped rather than rendered" do
    scene(focus: "sideways") { |s| s.with_line(speaker: "Aldren") { "Hm." } }

    assert_no_selector ".scene[data-focus]"
  end

  test "a fade-in draws the curtain, except when the panel is already open" do
    scene(fade_in: true) { |s| s.with_line(speaker: "Aldren") { "Hm." } }

    assert_selector ".scene[data-scene-fade-in-value=true] .scene__curtain"

    scene(fade_in: true, open: true) { |s| s.with_line(speaker: "Aldren") { "Hm." } }

    assert_no_selector ".scene__curtain"
    assert_selector ".scene[data-scene-fade-in-value=false]"
  end

  test "a line carries the focus and hold it moves the backdrop to" do
    scene { |s| s.play script.scene("meeting"), name: "x", thing: "y" }

    assert_selector ".scene__line[data-side=you][data-focus=right][data-hold-at='0.6']"
    assert_no_selector ".scene__line[data-side=npc][data-focus]"
  end

  test "plays a scripted scene, lines and answers alike" do
    scene { |s| s.play script.scene("meeting"), name: "Bramwyn", thing: "a lantern" }

    assert_selector ".scene__line", count: 2
    assert_selector ".scene__line[data-side=npc] .scene__line-body strong", text: "Bramwyn"
    assert_selector ".scene__line[data-side=you][data-background='/backgrounds/workbench.svg']"
    assert_selector ".scene__choices .choice[data-say='I brought a lantern.']", visible: :all
    assert_selector ".choice[data-field=user_character_class][data-value=Maker]", visible: :all
  end

  test "a line's own choices form a menu named after it, apart from the closing one" do
    scene { |s| s.play script.scene("meeting"), name: "x", thing: "y" }

    assert_selector ".scene__line[data-side=npc][data-menu='line-0']"
    assert_selector ".scene__choices-list[data-name='line-0'] .choice", count: 2, visible: :all
    assert_selector ".scene__choices-list[data-name='line-0'] .choice[data-say='Hm.']", visible: :all
    assert_selector ".scene__choices-list:not([data-name]) .choice", count: 2, visible: :all
    assert_no_selector ".scene__line[data-side=you][data-menu]"
  end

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

  test "no panel when the scene is not asking for anything" do
    scene { |s| s.with_line(speaker: "Aldren") { "Think on it." } }

    assert_no_selector ".scene__modal", visible: :all
  end

  test "the open flag is handed to the controller" do
    scene(open: true) { |s| s.with_line(speaker: "Aldren") { "Again, then." } }

    assert_selector ".scene[data-controller=scene][data-scene-open-value=true]"
  end
end
