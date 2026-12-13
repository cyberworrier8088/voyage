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

  private

  # Firefox empties the files of a DataTransfer passed to the ClipboardEvent constructor.
  def paste_image_on_body(name)
    page.execute_script(<<~JS, PNG, name)
      document.activeElement?.blur()
      const bytes = Uint8Array.from(atob(arguments[0]), (c) => c.charCodeAt(0))
      const transfer = new DataTransfer()
      transfer.items.add(new File([bytes], arguments[1], { type: "image/png" }))
      const paste = new Event("paste", { bubbles: true, cancelable: true })
      Object.defineProperty(paste, "clipboardData", { value: transfer })
      document.body.dispatchEvent(paste)
    JS
  end
end
