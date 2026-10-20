# frozen_string_literal: true

require "application_system_test_case"

class LandingShowcaseTest < ApplicationSystemTestCase
  POSES = { 0 => "look-left", 1 => "look-up", 2 => "look-right" }.freeze

  test "the voyager looks at whichever showcase card is hovered" do
    visit root_path

    list = find(".landing-showcase__list")
    execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", list)
    assert_selector ".landing-showcase__list.is-seen"
    settle ".landing-showcase__card"
    assert_equal "1", opacity("writing")
    screenshot "home-showcase-idle"

    POSES.each do |index, pose|
      find(".landing-showcase__card--#{index}").hover
      settle ".landing-voyager__pose"
      assert_equal "1", opacity(pose)
      assert_equal "0", opacity("writing")
      screenshot "home-showcase-#{pose}"
    end
  end

  private

  def settle(selector)
    evaluate_async_script(<<~JS)
      const done = arguments[0]
      const nodes = [ ...document.querySelectorAll(#{selector.to_json}) ]
      Promise.all(nodes.flatMap((node) => node.getAnimations().map((a) => a.finished))).then(done)
    JS
  end

  def opacity(pose)
    find(".landing-voyager__pose--#{pose}", visible: :all)
    evaluate_script("getComputedStyle(document.querySelector('.landing-voyager__pose--#{pose}')).opacity")
  end
end
