# frozen_string_literal: true

require "test_helper"

class AdminDocsTest < ActionDispatch::IntegrationTest
  setup { sign_in_as create_user(admin: true) }

  test "creating a doc through the form" do
    post admin_docs_path, params: { doc: {
      title: "Review rubric", heading: "Reviewing", audience: "reviewers", position: 1,
      published: "1", public_access: "0", slug: "", body: "## What to check\n\nA running thing."
    } }

    doc = Doc.sole
    assert_redirected_to admin_docs_path
    assert_equal "review-rubric", doc.slug
    assert doc.reviewers?
    assert doc.published?
    assert_equal "Review rubric", AdminAction.last.target.title
  end

  test "editing and removing a doc" do
    doc = Doc.create!(title: "Rules", heading: "Start", body: "Old.", published: false)

    get edit_admin_doc_path(doc)
    assert_response :success
    assert_select "textarea[name='doc[body]']", text: "Old."

    patch admin_doc_path(doc), params: { doc: { title: "House rules", heading: "Start", body: "New.", published: "1" } }
    assert_redirected_to admin_docs_path
    doc.reload
    assert_equal "House rules", doc.title
    assert_equal "rules", doc.slug, "an edit keeps the existing slug so links stay good"
    assert doc.published?

    delete admin_doc_path(doc)
    assert_redirected_to admin_docs_path
    assert_not Doc.exists?(doc.id)
  end
end
