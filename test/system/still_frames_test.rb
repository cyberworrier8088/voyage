# frozen_string_literal: true

require "application_system_test_case"

class StillFramesTest < ApplicationSystemTestCase
  STILL = ".devlog-media > canvas[data-still-frame]"

  setup do
    gif = Rack::Test::UploadedFile.new(Rails.public_path.join("emotes/yay.gif"), "image/gif", original_filename: "yay.gif")
    @devlog = create_devlog(create_project(user: create_user(username: "hornet"), title: "Needle Sharpener"),
                            media: [ gif ])
    sign_in_as create_user(username: "quirrel")
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
  end

  test "reduced animation shows GIFs as a still frame and switching it off brings them back" do
    visit feed_path
    assert_selector ".devlog-media > img[src$='yay.gif']"
    assert_no_selector "canvas[data-still-frame]"
    playing_box = box(".devlog-media > img")
    screenshot "reduced-animation/gif-playing"

    set_reduced_animation true
    assert_selector STILL
    assert_selector "#{STILL}[role='button'][aria-label='Play GIF: Attached to this devlog'] > img[src$='yay.gif']",
                    visible: :all
    assert_no_selector ".devlog-media > img"
    assert drawn?(STILL), "the still frame is blank"
    assert_equal playing_box, box(STILL)

    # The R2 service's public URL has no file name, so a GIF is marked by the #.gif fragment alone.
    add_image "from-r2", "#{rails_service_blob_path(@devlog.media.sole.blob.signed_id, 'media')}#.gif"
    add_image "from-query", "/emotes/yay.gif?v=2"
    add_image "not-a-gif", "/emotes/upvote.png"
    add_image "in-a-link", "/emotes/yay.gif?v=3", inside: "a"
    # Both are 50px wide: too small for a play mark, like an emote or an avatar.
    assert_selector "canvas[data-still-frame][aria-hidden='true']:not([tabindex]) > #from-r2", visible: :all
    assert_selector "a > canvas[data-still-frame][aria-hidden='true'] > #in-a-link", visible: :all
    page.execute_script("document.getElementById('in-a-link').remove()")
    assert_no_selector "a > canvas", visible: :all
    assert_selector "canvas[data-still-frame] > #from-query", visible: :all
    assert_selector "body > #not-a-gif"
    assert drawn?("canvas:has(> #from-r2)"), "the still frame of the R2-style URL is blank"

    page.execute_script("document.getElementById('from-query').src = '/emotes/upvote.png'")
    assert_selector "body > #from-query"
    page.execute_script("document.getElementById('from-r2').hidden = true")
    assert_selector "body > #from-r2", visible: :all
    screenshot "reduced-animation/gif-still"

    # A GIF that has not finished loading is hidden, not left playing, until its still can be drawn.
    page.execute_script(<<~JS)
      const img = document.createElement("img")
      img.id = "not-loaded-yet"
      img.loading = "lazy"
      img.style.cssText = "display: block; margin-top: 300vh"
      img.src = "/emotes/yay.gif?v=4"
      document.body.append(img)
    JS
    assert_selector "body > #not-loaded-yet[data-still-frame-pending]", visible: :all
    assert_equal "hidden", page.evaluate_script("getComputedStyle(document.getElementById('not-loaded-yet')).visibility")
    page.execute_script("document.getElementById('not-loaded-yet').scrollIntoView()")
    assert_selector "canvas[data-still-frame] > #not-loaded-yet:not([data-still-frame-pending])", visible: :all
    add_image "broken", "/emotes/missing.gif"
    assert_selector "body > #broken:not([data-still-frame-pending])", visible: :all
    page.execute_script("window.scrollTo(0, 0)")

    page.execute_script("Turbo.visit(arguments[0])", projects_path)
    assert_no_selector ".devlog-media"
    page.go_back
    assert_selector STILL
    assert drawn?(STILL), "the still frame is blank after a restore from the Turbo page cache"

    find(STILL).click
    assert_selector ".devlog-media > img[src$='yay.gif']"
    set_reduced_animation true
    assert_selector ".devlog-media > img[src$='yay.gif']"
    assert_no_selector STILL
    page.refresh
    assert_selector STILL
    find(STILL).send_keys(:enter)
    assert_selector ".devlog-media > img[src$='yay.gif']:focus"
    assert_no_selector STILL
    page.refresh
    assert_selector STILL

    set_reduced_animation false
    assert_selector ".devlog-media > img[src$='yay.gif']"
    assert_no_selector "canvas[data-still-frame]"
    # A page restored from Turbo's cache can still carry the attribute after the mode is switched off.
    page.execute_script("document.querySelector('.devlog-media > img').setAttribute('data-still-frame-pending', '')")
    assert_equal "visible", page.evaluate_script("getComputedStyle(document.querySelector('.devlog-media > img')).visibility")
    assert_equal playing_box, box(".devlog-media > img")
  end

  # Ways it could fail: the animated WebP list misses a bundled file, the frozen WebP gets a play button,
  # or the switch leaves CSS transitions and looping animations running.
  test "reduced animation freezes bundled animated WebP and collapses CSS motion" do
    assert_includes AnimatedImages.paths, "/figures/nova-talk.webp"
    assert_not AnimatedImages.animated?(Rails.public_path.join("logo-480.webp"))

    visit feed_path
    assert_selector "img.pagedoll", visible: :all
    assert_operator transition_seconds(".dock__item"), :>, 0.01

    set_reduced_animation true
    page.execute_script("document.querySelector('.pagedoll').scrollIntoView()")
    assert_selector "canvas[data-still-frame].pagedoll:not([role='button']) > img", visible: :all
    assert drawn?("canvas.pagedoll"), "the still frame is blank"
    assert_operator transition_seconds(".dock__item"), :<, 0.001
    assert_empty page.evaluate_script("document.getAnimations().filter((a) => a.playState === 'running').map((a) => a.animationName)")
    screenshot "reduced-animation/webp-still"

    set_reduced_animation false
    assert_selector "img.pagedoll", visible: :all
    assert_no_selector "canvas[data-still-frame]"
  end

  private

  def transition_seconds(selector)
    page.evaluate_script("parseFloat(getComputedStyle(document.querySelector(arguments[0])).transitionDuration)", selector)
  end

  def set_reduced_animation(on)
    page.execute_script(<<~JS, on ? "on" : "off")
      localStorage.setItem("keep:reduced-animation", arguments[0])
      window.dispatchEvent(new CustomEvent("keep:settings-changed"))
    JS
  end

  def add_image(id, src, inside: nil)
    page.execute_script(<<~JS, id, src, inside)
      const img = document.createElement("img")
      img.id = arguments[0]
      img.alt = ""
      img.src = arguments[1]
      const parent = arguments[2] ? document.body.appendChild(document.createElement(arguments[2])) : document.body
      parent.append(img)
    JS
  end

  def box(selector)
    page.evaluate_script(<<~JS, selector)
      (({ width, height }) => [ Math.round(width), Math.round(height) ])(document.querySelector(arguments[0]).getBoundingClientRect())
    JS
  end

  def drawn?(selector)
    page.evaluate_script(<<~JS, selector)
      (() => {
        const canvas = document.querySelector(arguments[0])
        return canvas.getContext("2d").getImageData(0, 0, canvas.width, canvas.height).data.some((value) => value > 0)
      })()
    JS
  end
end
