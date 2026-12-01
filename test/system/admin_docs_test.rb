# frozen_string_literal: true

require "application_system_test_case"

class AdminDocsSystemTest < ApplicationSystemTestCase
  test "an admin deletes a doc from its edit page" do
    doc = Doc.create!(title: "House rules", heading: "Start", body: "Be kind.", published: true)
    sign_in_as create_user(name: "Elderbug", admin: true)
    visit edit_admin_doc_path(doc)

    accept_confirm { click_on "Delete" }

    assert_text "House rules removed."
    assert_not Doc.exists?(doc.id)
    screenshot "admin_doc_deleted"
  end

  test "an admin deletes a doc from the docs list" do
    kept = Doc.create!(title: "Review rubric", heading: "Reviewing", body: "Check it runs.", published: true)
    doc = Doc.create!(title: "House rules", heading: "Start", body: "Be kind.", published: true)
    sign_in_as create_user(name: "Elderbug", admin: true)
    visit admin_docs_path
    screenshot "admin_docs_index"

    accept_confirm { click_on "Delete House rules" }

    assert_text "House rules removed."
    assert_not Doc.exists?(doc.id)
    assert Doc.exists?(kept.id)
    screenshot "admin_doc_deleted_from_index"
  end

  test "an admin moves a doc down inside its heading" do
    %w[Alpha Beta Gamma].each { |title| Doc.create!(title: title, heading: "Start", body: "Text.", published: true) }
    sign_in_as create_user(name: "Elderbug", admin: true)
    visit admin_docs_path

    click_on "Move Alpha down"

    assert_selector "tbody tr:nth-child(2)", text: "Alpha"
    assert_equal %w[Beta Alpha Gamma], Doc.in_order.pluck(:title)
    assert_button "Move Beta up", disabled: true
    screenshot "admin_docs_reordered"
  end

  test "an admin imports a folder of docs and images, then reads the embedded image" do
    sign_in_as create_user(name: "Elderbug", admin: true)
    visit new_admin_doc_import_path
    screenshot "admin_doc_import_form"

    attach_file "Files", %w[tracking.md shipping.md tracking-time.png].map { |name| file_fixture("docs/#{name}").to_s }
    choose "Replace"
    click_on "Import"

    assert_text "2 created, 0 updated, 0 unchanged, 0 deleted, 1 image."
    visit doc_path("tracking-time")
    assert_selector ".doc-body img[alt='the timer']"
    screenshot "doc_with_embedded_image"

    visit docs_path
    assert_selector ".doc-card__cover"
    screenshot "docs_index_with_cover"
    visit doc_path("shipping-a-project")
    assert_selector ".doc__cover"
    screenshot "doc_with_cover"
  end
end
