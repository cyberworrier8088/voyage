# frozen_string_literal: true

require "application_system_test_case"

class PasteUploadSystemTest < ApplicationSystemTestCase
  PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="

  setup do
    @maker = create_user
    @project = create_project(user: @maker)
    sign_in_as(@maker)
  end

  test "images pasted with nothing focused are added to the devlog composer one after another" do
    visit project_path(@project)
    assert_text "Ctrl+V to paste images"

    paste_image_on_body("first.png")
    paste_image_on_body("second.png")

    assert_selector ".composer__file-item", count: 2
    assert_equal 2, page.evaluate_script("document.getElementById('devlog_media').files.length")
    scroll_to find(".composer"), align: :center
    screenshot "paste_upload_devlog"
  end

  test "an image pasted with nothing focused fills the project screenshot field" do
    visit edit_project_path(@project)
    assert_text "Ctrl+V to paste a new image."

    paste_image_on_body("cover.png")

    assert_equal "cover.png", page.evaluate_script("document.getElementById('project_screenshot').files[0]?.name")
    scroll_to find("#project_screenshot"), align: :center
    screenshot "paste_upload_screenshot"
  end

  test "an image pasted into the description keeps the project screenshot already chosen" do
    visit edit_project_path(@project)
    paste_image_on_body("cover.png")

    prevented = paste_image_on("#project_description", "other.png")

    assert_not prevented
    assert_equal "cover.png", page.evaluate_script("document.getElementById('project_screenshot').files[0]?.name")
  end

  test "the same file dropped twice on the devlog composer is attached once" do
    visit project_path(@project)

    2.times { paste_image_on_body("same.png", last_modified: 1) }

    assert_equal 1, page.evaluate_script("document.getElementById('devlog_media').files.length")
  end

  test "text copied from an office app pastes as text, not as the picture that comes with it" do
    visit project_path(@project)

    prevented = paste_image_on("#devlog_body", "cells.png", text: "a1 b1")

    assert_not prevented
    assert_equal 0, page.evaluate_script("document.getElementById('devlog_media').files.length")
  end

  private

  def paste_image_on_body(name, last_modified: nil) = paste_image_on("body", name, last_modified: last_modified)

  # Firefox empties the files of a DataTransfer passed to the ClipboardEvent constructor.
  def paste_image_on(selector, name, text: nil, last_modified: nil)
    page.evaluate_script(<<~JS, PNG, name, selector, text, last_modified)
      (() => {
        const [png, name, selector, text, lastModified] = arguments
        document.activeElement?.blur()
        const bytes = Uint8Array.from(atob(png), (c) => c.charCodeAt(0))
        const transfer = new DataTransfer()
        if (text) transfer.setData("text/plain", text)
        transfer.items.add(new File([bytes], name, { type: "image/png", ...(lastModified ? { lastModified } : {}) }))
        const paste = new Event("paste", { bubbles: true, cancelable: true })
        Object.defineProperty(paste, "clipboardData", { value: transfer })
        document.querySelector(selector).dispatchEvent(paste)
        return paste.defaultPrevented
      })()
    JS
  end
end
