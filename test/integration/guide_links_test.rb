# frozen_string_literal: true

require "test_helper"

class GuideLinksTest < ActionDispatch::IntegrationTest
  SLUGS = %w[shipping-a-project tracking-time hardware-projects circuits-quests-and-streaks currency
             what-is-voyage].freeze

  setup do
    @user = connected_user
    sign_in_as @user
  end

  test "each page links to its guide when the doc is published" do
    SLUGS.each { |slug| create_doc(slug) }
    project = create_project(user: @user)

    get project_path(project)
    assert_select "#ship a[href=?][target=_blank]", doc_path("shipping-a-project"), text: "Shipping guide"
    assert_select ".balance-popover a[href=?]", doc_path("currency"), text: "Currency guide"
    File.write(Rails.root.join("tmp/screenshots/guide_links_project.html"), response.body)

    queries = capture_docs_queries { get edit_project_path(project) }
    assert_select ".time-tracked .plate__head a[href=?][target=_blank]", doc_path("tracking-time"),
                  text: "Tracking guide"
    assert_select ".the-work a[href=?][target=_blank]", doc_path("hardware-projects"), text: "Hardware guide"
    assert_equal 1, queries.size, "three guide links on one page should share one docs query"

    project.destroy!
    get projects_path
    assert_select "a[href=?]", doc_path("what-is-voyage"), text: "Getting started"

    create_circuit(@user, connected_user)
    get circuit_path
    follow_redirect!
    assert_select "#hint-circuit a[href=?]", doc_path("circuits-quests-and-streaks"), text: "Circuits guide"
  end

  test "no link is rendered for a doc that is missing, a draft, or for another audience" do
    create_doc("shipping-a-project", published: false)
    create_doc("tracking-time", audience: :reviewers)
    project = create_project(user: @user)

    get project_path(project)
    assert_select "#ship"
    assert_select "#ship a.link", count: 0
    assert_select ".balance-popover a", count: 0

    get edit_project_path(project)
    assert_select ".time-tracked .plate__head a", count: 0
    assert_select ".the-work a.link", count: 0

    project.destroy!
    get projects_path
    assert_select "a", text: "Getting started", count: 0
    assert_select "a", text: "Start a project"

    create_circuit(@user, connected_user)
    get circuit_path
    follow_redirect!
    assert_select "#hint-circuit"
    assert_select "#hint-circuit a", count: 0
  end

  test "an admin gets no link to a draft" do
    create_doc("currency", published: false)
    sign_in_as create_user(admin: true)

    get projects_path
    assert_select ".balance-popover"
    assert_select ".balance-popover a", count: 0
  end

  private

  def create_doc(slug, **attrs)
    Doc.create!({ title: slug.humanize, slug: slug, heading: "Guides", published: true, body: "Text." }.merge(attrs))
  end

  def capture_docs_queries(&block)
    queries = []
    subscriber = ->(*, payload) { queries << payload[:sql] if payload[:sql].match?(/FROM "docs"/) }
    ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record", &block)
    queries
  end
end
