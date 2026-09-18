# frozen_string_literal: true

require "test_helper"

class AdminDocsTest < ActionDispatch::IntegrationTest
  setup { sign_in_as create_user(admin: true) }

  test "non-admins get a 404 on every admin docs route" do
    doc = Doc.create!(title: "Rules", heading: "Start", body: "x")
    sign_in_as create_reviewer

    get admin_docs_path
    assert_response :not_found
    get edit_admin_doc_path(doc)
    assert_response :not_found
    post admin_docs_path, params: { doc: { title: "Hacked", heading: "x", body: "x" } }
    assert_response :not_found
    delete admin_doc_path(doc)
    assert_response :not_found
    assert Doc.exists?(doc.id)
  end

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

  test "a public doc for reviewers is refused with the form re-rendered" do
    post admin_docs_path, params: { doc: {
      title: "Rubric", heading: "Reviewing", audience: "reviewers", public_access: "1", body: "x"
    } }

    assert_response :unprocessable_content
    assert_select "body", text: /can only be set on a doc for everyone/
    assert_equal 0, Doc.count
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

  test "the index lists every doc with its state, and the dashboard links to it" do
    Doc.create!(title: "Rules", heading: "Start", body: "x", published: true, public_access: true)
    Doc.create!(title: "Keys", heading: "Admin", body: "x", audience: :admins)

    get admin_root_path
    assert_select "a[href=?]", admin_docs_path

    get admin_docs_path
    assert_select "td", text: "Public"
    assert_select ".chip", text: "Draft"
    assert_select ".chip", text: "Published"
    assert_select "a[href=?]", new_admin_doc_path
  end
end
