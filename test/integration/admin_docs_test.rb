# frozen_string_literal: true

require "test_helper"

class AdminDocsTest < ActionDispatch::IntegrationTest
  setup { sign_in_as create_user(admin: true) }

  test "creating a doc through the form" do
    post admin_docs_path, params: { doc: {
      title: "Review rubric", heading: "Reviewing", audience: "reviewers",
      published: "1", public_access: "0", slug: "", body: "## What to check\n\nA running thing."
    } }

    doc = Doc.sole
    assert_redirected_to admin_docs_path
    assert_equal "review-rubric", doc.slug
    assert doc.reviewers?
    assert doc.published?
    assert_equal "Review rubric", AdminAction.last.target.title
  end

  test "up and down buttons reorder docs inside their heading" do
    stamp = 2.days.ago.change(usec: 0)
    alpha, beta, gamma = %w[Alpha Beta Gamma].map do |title|
      Doc.create!(title: title, heading: "Start", body: "Text.", updated_at: stamp)
    end
    other = Doc.create!(title: "Rubric", heading: "Reviewing", body: "Text.", position: 7)
    titles = -> { Doc.where(heading: "Start").in_order.pluck(:title) }
    assert_equal [ 0, 0, 0 ], [ alpha, beta, gamma ].map(&:position), "the docs start tied, sorted by title"

    get admin_docs_path
    assert_select "form[action=?] button[disabled]", move_admin_doc_path(alpha, direction: "up")
    assert_select "form[action=?] button:not([disabled])", move_admin_doc_path(alpha, direction: "down")
    assert_select "form[action=?] button[disabled]", move_admin_doc_path(gamma, direction: "down")
    assert_select "form[action=?] button[disabled]", move_admin_doc_path(other, direction: "up")
    assert_select "form[action=?] button[disabled]", move_admin_doc_path(other, direction: "down")

    patch move_admin_doc_path(alpha, direction: "down")
    assert_redirected_to admin_docs_path
    assert_equal %w[Beta Alpha Gamma], titles.call

    patch move_admin_doc_path(gamma, direction: "up")
    assert_equal %w[Beta Gamma Alpha], titles.call

    patch move_admin_doc_path(beta, direction: "up")
    patch move_admin_doc_path(alpha, direction: "down")
    patch move_admin_doc_path(alpha, direction: "sideways", page: 2)
    assert_redirected_to admin_docs_path(page: 2)
    assert_equal %w[Beta Gamma Alpha], titles.call, "a move past either end or in an unknown direction changes nothing"

    assert_equal 7, other.reload.position
    assert_equal stamp, alpha.reload.updated_at, "reordering isn't an edit"

    post admin_docs_path, params: { doc: { title: "Aardvark", heading: "Start", body: "Text.", published: "1" } }
    assert_equal %w[Beta Gamma Alpha Aardvark], titles.call, "a new doc goes last in its heading"

    patch admin_doc_path(beta), params: { doc: { heading: "Reviewing" } }
    assert_equal %w[Rubric Beta], Doc.where(heading: "Reviewing").in_order.pluck(:title), "a doc moved to another heading goes last there"
    patch admin_doc_path(beta), params: { doc: { title: "Beta two" } }
    assert_equal 8, beta.reload.position, "an edit that keeps the heading keeps the position"

    get admin_docs_path
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/admin_docs_reordered.html"), response.body)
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
