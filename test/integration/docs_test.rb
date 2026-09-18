# frozen_string_literal: true

require "test_helper"

class DocsTest < ActionDispatch::IntegrationTest
  setup do
    @general = Doc.create!(title: "Welcome aboard", heading: "Getting started", published: true,
                           body: "# Welcome\n\nHere is how it works.\n\n## Shipping\n\nShip **often**.")
    @public = Doc.create!(title: "Code of conduct", heading: "Getting started", published: true,
                          public_access: true, body: "Be kind.")
    @reviewing = Doc.create!(title: "Review rubric", heading: "Reviewing", published: true,
                             audience: :reviewers, body: "Look for a running thing.")
    @fulfilling = Doc.create!(title: "Packing orders", heading: "Fulfilment", published: true,
                              audience: :fulfillers, body: "Wrap it well.")
    @draft = Doc.create!(title: "Half written", heading: "Getting started", published: false, body: "Soon.")
  end

  test "a signed-out visitor reads only public docs, and is sent to sign in for the rest" do
    get docs_path
    assert_response :success
    assert_select "a", text: "Code of conduct"
    assert_select "a", text: "Welcome aboard", count: 0
    assert_select "a[href=?]", root_path, text: /Sign in/

    get doc_path(@public)
    assert_response :success
    assert_select ".doc-body", text: /Be kind/

    get doc_path(@general)
    assert_redirected_to root_path
    assert_equal doc_path(@general), session[:return_to]
  end

  test "a participant reads general docs grouped by heading, and nothing role-specific" do
    sign_in_as(create_user)

    get docs_path
    assert_select "h2", text: "Getting started"
    assert_select "h2", text: "Reviewing", count: 0
    assert_select "a", text: "Welcome aboard"
    assert_select "a", text: "Review rubric", count: 0
    assert_select "a", text: "Half written", count: 0

    get doc_path(@reviewing)
    assert_response :not_found
    get doc_path(@draft)
    assert_response :not_found
  end

  test "a doc renders its markdown with linkable section headings and a nav marking the current page" do
    sign_in_as(create_user)

    get doc_path(@general)
    assert_response :success
    assert_select ".doc-body h2#shipping", text: "Shipping"
    assert_select ".doc-body strong", text: "often"
    assert_select ".doc-nav a[aria-current=page]", text: "Welcome aboard"
    assert_select "a[href=?]", edit_admin_doc_path(@general), count: 0
  end

  test "reviewers and fulfillers each get their own docs on top of the general ones" do
    sign_in_as(create_reviewer)
    get docs_path
    assert_select "a", text: "Review rubric"
    assert_select "a", text: "Packing orders", count: 0

    sign_in_as(create_user(role: :fulfiller))
    get docs_path
    assert_select "a", text: "Packing orders"
    assert_select "a", text: "Review rubric", count: 0
    get doc_path(@fulfilling)
    assert_response :success
  end

  test "an admin sees everything, drafts flagged, with a way into the editor" do
    sign_in_as(create_user(admin: true))

    get docs_path
    %w[Welcome\ aboard Review\ rubric Packing\ orders Half\ written].each { |t| assert_select "a", text: t }
    assert_select ".doc-nav__flag", text: "Draft"

    get doc_path(@draft)
    assert_response :success
    assert_select ".chip", text: /Draft/
    assert_select "a[href=?]", edit_admin_doc_path(@draft)
  end

  test "the sidebar links to the docs" do
    sign_in_as(create_user)
    get overview_path
    assert_select ".sidebar a[href=?]", docs_path
  end
end
