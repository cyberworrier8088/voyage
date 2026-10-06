# frozen_string_literal: true

require "test_helper"

class AdminDocImportsTest < ActionDispatch::IntegrationTest
  setup { sign_in_as create_user(admin: true) }

  def upload(*names)
    post admin_doc_import_path, params: {
      import: { files: names.map { |name| fixture_file_upload("docs/#{name}", "text/markdown") } }
    }
  end

  test "non-admins get a 404" do
    sign_in_as create_reviewer

    get new_admin_doc_import_path
    assert_response :not_found
    upload "welcome.md"
    assert_response :not_found
    assert_equal 0, Doc.count
  end

  test "importing markdown files creates published docs that render on the site" do
    upload "welcome.md", "review-rubric.md"

    assert_redirected_to admin_docs_path
    follow_redirect!
    assert_select "body", text: /2 created, 0 updated, 0 unchanged/

    welcome = Doc.find_by!(slug: "welcome-aboard")
    assert_equal [ "Welcome aboard", "Getting started", "everyone", 1, true, true ],
                 [ welcome.title, welcome.heading, welcome.audience, welcome.position, welcome.public_access, welcome.published ]
    assert welcome.body.start_with?("Here is how Voyage works.")
    assert_equal "reviewers", Doc.find_by!(slug: "review-rubric").audience
    assert_equal 2, AdminAction.where(action: "doc.created").count

    delete sign_out_path
    get doc_path(welcome)
    assert_response :success
    assert_select ".doc-body strong", text: "often"
    File.write(Rails.root.join("tmp/screenshots/doc-import-public.html").tap { |p| p.dirname.mkpath }, response.body)
  end

  test "re-importing updates changed docs, leaves the rest alone and keeps an unpublished doc unpublished" do
    upload "welcome.md", "review-rubric.md"
    welcome = Doc.find_by!(slug: "welcome-aboard")
    welcome.update!(body: "Edited in the admin form.", published: false)
    rubric_stamp = Doc.find_by!(slug: "review-rubric").updated_at

    upload "welcome.md", "review-rubric.md"

    follow_redirect!
    assert_select "body", text: /0 created, 1 updated, 1 unchanged/
    welcome.reload
    assert welcome.body.start_with?("Here is how Voyage works.")
    assert_not welcome.published?
    assert_equal rubric_stamp, Doc.find_by!(slug: "review-rubric").updated_at
  end

  test "one bad file stops the whole import and names the file" do
    upload "welcome.md", "no-frontmatter.md", "typo-field.md"

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /no-frontmatter\.md/
    assert_select "[role=alert]", text: /typo-field\.md.*public-access/
    assert_equal 0, Doc.count
  end

  test "two files with the same slug are refused" do
    upload "welcome.md", "also-welcome.md"

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /welcome-aboard/
    assert_equal 0, Doc.count
  end

  test "submitting with no files asks for some" do
    post admin_doc_import_path, params: { import: { files: [ "" ] } }

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /Choose at least one/
  end
end
