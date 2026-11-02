# frozen_string_literal: true

require "test_helper"

class AdminDocImportsTest < ActionDispatch::IntegrationTest
  setup { sign_in_as create_user(admin: true) }

  def upload(*names, mode: "merge")
    files = names.map do |name|
      fixture_file_upload("docs/#{name}", name.end_with?(".md") ? "text/markdown" : "application/octet-stream")
    end
    post admin_doc_import_path, params: { import: { files: files, mode: mode } }
  end

  test "a folder upload stores images, embeds them in docs and skips other files" do
    upload "welcome.md", "tracking.md", "tracking-time.png", "workspace.json"

    follow_redirect!
    assert_select "body", text: /2 created, 0 updated, 0 unchanged, 1 image, 1 other file skipped/
    image = DocImage.find_by!(name: "tracking-time.png")
    assert_equal "image/png", image.file.content_type

    delete sign_out_path
    get doc_path("tracking-time")
    assert_response :success
    assert_select ".doc-body img[alt='the timer'][src=?]", image.url
    assert_select ".doc-body img[alt='the same timer'][title='Timer'][src=?]", image.url
    assert_select ".doc-body img[alt='remote'][src='https://example.com/tracking-time.png']"
    File.write(Rails.root.join("tmp/screenshots/doc-import-images.html").tap { |p| p.dirname.mkpath }, response.body)
  end

  test "a leading image becomes the cover, shown on the doc and its card but not in the excerpt" do
    upload "shipping.md", "tracking-time.png"

    follow_redirect!
    doc = Doc.find_by!(slug: "shipping-a-project")
    image = DocImage.find_by!(name: "tracking-time.png")
    assert_equal [ "tracking-time.png", "Ship it when it runs." ], [ doc.cover, doc.body ]
    assert_equal "Ship it when it runs.", doc.excerpt

    delete sign_out_path
    get docs_path
    assert_select ".doc-card--cover .doc-card__cover[src=?]", image.url
    assert_select ".doc-card", text: /tracking-time/, count: 0
    get doc_path(doc)
    assert_select ".doc .doc__cover[src=?]", image.url
    assert_select ".doc-body img", count: 0
    File.write(Rails.root.join("tmp/screenshots/doc-cover.html").tap { |p| p.dirname.mkpath }, response.body)
  end

  test "a doc that embeds an image missing from the upload is refused" do
    upload "missing-image.md", "tracking-time.png"

    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /missing-image\.md.*nowhere\.png/
    assert_equal [ 0, 0 ], [ Doc.count, DocImage.count ]
  end

  test "replace deletes docs and images missing from the upload" do
    upload "welcome.md", "tracking.md", "tracking-time.png"
    upload "review-rubric.md", mode: "replace"

    follow_redirect!
    assert_select "body", text: /1 created, 0 updated, 0 unchanged, 2 deleted/
    assert_equal [ "review-rubric" ], Doc.pluck(:slug)
    assert_equal 0, DocImage.count
    assert_equal 2, AdminAction.where(action: "doc.destroyed").count
  end

  test "merge keeps docs out of the upload, lets a doc embed an image stored earlier and replaces a re-uploaded image" do
    upload "welcome.md", "tracking-time.png"
    first_blob = DocImage.find_by!(name: "tracking-time.png").file.blob
    upload "tracking.md"

    follow_redirect!
    assert_select "body", text: /1 created, 0 updated, 0 unchanged\./
    assert_equal 2, Doc.count

    upload "tracking.md", "tracking-time.png"
    follow_redirect!
    assert_select "body", text: /0 created, 0 updated, 1 unchanged, 1 image\./
    assert_equal 1, DocImage.count
    assert_not_equal first_blob.id, DocImage.find_by!(name: "tracking-time.png").file.blob.id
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
end
