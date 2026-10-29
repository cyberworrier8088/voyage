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
end
