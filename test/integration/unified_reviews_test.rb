# frozen_string_literal: true

require "test_helper"

class UnifiedReviewsTest < ActionDispatch::IntegrationTest
  setup do
    @admin = create_user(admin: true)
    @reviewer = create_reviewer
    @project = create_shipped_project
    @project.approve!(reviewer: @reviewer, message: "Good.", justification: nil,
                      hours: @project.next_hour_review(reviewer: @reviewer))
    @review = @project.reload.hour_reviews.sole
    @review.update!(airtable_record_id: "recExp", exported_at: Time.current)
  end

  def with_ysws
    config = Rails.application.config.airtable
    was = config.ysws_base_id
    config.ysws_base_id = "appYsws"
    with_airtable { yield }
  ensure
    config.ysws_base_id = was
  end

  def record_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode('YSWS Project Submission')}/recExp")

  def stub_tables
    stub_airtable(airtable_url("/v0/meta/bases/appYsws/tables"),
                  { tables: [ { id: "tblY", name: "YSWS Project Submission" } ] })
  end

  test "every unified review route 404s for a participant and a reviewer" do
    requests = [
      [ :get, review_unified_reviews_path ],
      [ :get, review_unified_review_path(@review) ],
      [ :post, submit_review_unified_review_path(@review) ],
      [ :post, revert_review_unified_review_path(@review), { reason: "No." } ],
      [ :post, return_review_review_unified_review_path(@review), { reason: "No." } ],
      [ :post, message_review_unified_review_path(@review), { recipient: "reviewer", text: "Hi." } ]
    ]

    [ create_user, @reviewer ].each do |user|
      sign_in_as(user)
      requests.each do |verb, path, params|
        public_send(verb, path, params: params)
        assert_response :not_found, "#{verb.upcase} #{path} should 404 for #{user.role}"
      end

      get user == @reviewer ? review_root_path : overview_path
      assert_response :success
      assert_select "a", text: "Unified DB reviews", count: 0
    end
  end

  test "the tabs split rounds by state" do
    submitted = create_shipped_project(title: "Another Thing")
    submitted.approve!(reviewer: @reviewer, message: "Fine.", justification: nil,
                       hours: submitted.next_hour_review(reviewer: @reviewer))
    submitted_review = submitted.reload.hour_reviews.sole
    submitted_review.update!(airtable_record_id: "recSub", exported_at: Time.current,
                             unified_submitted_at: Time.current,
                             unified_submitted_by_id: @admin.id)

    sign_in_as(@admin)
    get review_unified_reviews_path

    assert_response :success
    assert_select "td", text: @project.title
    assert_select "td", { text: submitted.title, count: 0 }

    get review_unified_reviews_path(tab: "submitted")

    assert_select "td", text: submitted.title
    assert_select "td", { text: @project.title, count: 0 }
  end

  test "the record page shows every Airtable field and the record links" do
    stub_airtable(record_url, { id: "recExp", createdTime: "2026-09-01T00:00:00.000Z",
                                fields: { "Email" => "a@b.c",
                                          "Some Later Field" => "added by automation" } })
    stub_tables

    sign_in_as(@admin)
    with_ysws { get review_unified_review_path(@review) }

    assert_response :success
    assert_select "dt", text: "Email"
    assert_select "dd", text: /a@b\.c/
    assert_select "dt", text: "Some Later Field"
    assert_select "a[href=?]", "https://airtable.com/appYsws/tblY/recExp"
  ensure
    Rails.cache.delete("airtable/appYsws/table_id/YSWS Project Submission")
  end

  test "the record page still renders when Airtable is down" do
    stub_request(:any, record_url).to_timeout

    sign_in_as(@admin)
    with_ysws { get review_unified_review_path(@review) }

    assert_response :success
    assert_select "p", text: /could not be fetched/
    assert_select "dd", text: /recExp/
  end

  test "submitting ticks the checkbox and stamps the round" do
    stub_airtable(record_url, { id: "recExp", fields: {} })

    sign_in_as(@admin)
    with_ysws { post submit_review_unified_review_path(@review) }

    assert_redirected_to review_unified_review_path(@review)
    assert_requested(:patch, record_url) do |request|
      JSON.parse(request.body)["fields"] == { Airtable::YswsRecord::SUBMIT_FIELD => true }
    end
    assert @review.reload.unified_submitted?
    assert_equal @admin.id, @review.unified_submitted_by_id
  end

  test "a failed submit stamps nothing" do
    stub_request(:any, record_url).to_timeout

    sign_in_as(@admin)
    with_ysws { post submit_review_unified_review_path(@review) }

    assert_redirected_to review_unified_review_path(@review)
    assert_not @review.reload.unified_submitted?
  end

  test "reverting from the page rejects the project and claws the coins" do
    user = @project.user
    before = user.coins

    sign_in_as(@admin)
    post revert_review_unified_review_path(@review), params: { reason: "The repo is empty." }

    assert_redirected_to review_unified_review_path(@review)
    assert @project.reload.rejected?
    assert @review.reload.reverted?
    assert_equal before - LedgerEntry::COIN_VALUES["approved"], user.reload.coins
  end

  test "a revert without a reason does nothing" do
    sign_in_as(@admin)
    post revert_review_unified_review_path(@review), params: { reason: "  " }

    assert @project.reload.approved?
  end

  test "an overlong reason is refused, not crashed on" do
    sign_in_as(@admin)
    post revert_review_unified_review_path(@review), params: { reason: "x" * 2_001 }

    assert @project.reload.approved?

    post return_review_review_unified_review_path(@review), params: { reason: "x" * 2_001 }

    assert_not ReviewReturn.exists?
  end

  def corrected_project
    project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 10 * 3600)
    project.approve!(reviewer: @reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: @reviewer))
    project.reload.hour_reviews.sole.tap do |review|
      review.update!(airtable_record_id: "recExp", exported_at: Time.current)
    end
  end

  test "an admin corrects the approved hours with a reason, and Airtable gets the new figure" do
    review = corrected_project
    stub_airtable(record_url, { id: "recExp", fields: {} })

    sign_in_as(@admin)
    with_ysws do
      post correct_hours_review_unified_review_path(review), params: { approved_hours: "4", reason: "  " }
      assert_equal "A correction needs a reason.", flash[:alert]
      assert_equal 10.0, review.reload.approved_hours

      post correct_hours_review_unified_review_path(review),
           params: { approved_hours: "4", reason: "Typed 10 for 1.0." }
    end

    assert_redirected_to review_unified_review_path(review)
    assert_equal 4.0, review.reload.approved_hours
    assert_equal @admin, review.corrected_by
    assert_requested :patch, record_url do |request|
      JSON.parse(request.body).dig("fields", "Optional - Override Hours Spent") == 4.0
    end
  end

  test "a correction Airtable refuses changes nothing here" do
    review = corrected_project
    stub_airtable(record_url, {}, status: 503)

    sign_in_as(@admin)
    with_ysws do
      post correct_hours_review_unified_review_path(review),
           params: { approved_hours: "4", reason: "Typed 10 for 1.0." }
    end

    assert_match(/Airtable could not be updated/, flash[:alert])
    assert_equal 10.0, review.reload.approved_hours
  end

  test "a reverted round cannot be submitted to the Unified DB" do
    @review.update!(reverted_at: Time.current, reverted_by_id: @admin.id)

    sign_in_as(@admin)
    with_ysws { post submit_review_unified_review_path(@review) }

    assert_redirected_to review_unified_review_path(@review)
    assert_not @review.reload.unified_submitted?
    assert_not_requested :patch, record_url
  end

  test "returning opens a return and logs it internally" do
    sign_in_as(@admin)
    post return_review_review_unified_review_path(@review),
         params: { reason: "The justification is one word." }

    assert_redirected_to review_unified_review_path(@review)
    open_return = @review.reload.open_return
    assert_equal "The justification is one word.", open_return.reason
    assert_equal @admin.id, open_return.requested_by_id
    assert @project.events.internal.exists?(kind: :returned)
    assert @project.reload.approved?, "a return never touches the verdict"
  end

  test "the reviewer sees and resolves their return" do
    ReviewReturn.create!(hour_review: @review, requested_by: @admin, reason: "Too thin.")
    stub_airtable(record_url, { id: "recExp", fields: {} })

    sign_in_as(@reviewer)
    get review_root_path

    assert_select "a", text: @project.title

    get review_project_path(@project)

    assert_select "blockquote", text: /Too thin\./

    with_ysws do
      patch review_return_path(@review.open_return),
            params: { corrected_justification: "The hours match the commit history." }
    end

    assert_redirected_to review_project_path(@project)
    assert_nil @review.reload.open_return
    assert_requested(:patch, record_url)
  end

  test "another reviewer cannot resolve someone else's return" do
    review_return = ReviewReturn.create!(hour_review: @review, requested_by: @admin,
                                         reason: "Too thin.")

    sign_in_as(create_reviewer)
    patch review_return_path(review_return), params: { corrected_justification: "Mine now." }

    assert_response :not_found
    assert @review.reload.open_return
  end

  test "messages land as internal events" do
    sign_in_as(@admin)
    post message_review_unified_review_path(@review),
         params: { recipient: "submitter", text: "Your demo link 404s." }

    assert_redirected_to review_unified_review_path(@review)
    event = @project.events.internal.where(kind: :commented).last
    assert_includes event.body, "[to the submitter] Your demo link 404s."
  end

  test "the stats table counts decisions, reverts and returns per reviewer" do
    other = create_shipped_project
    other.reject!(reviewer: @reviewer, reason: "Needs a demo.")
    ReviewReturn.create!(hour_review: @review, requested_by: @admin, reason: "Thin.")

    sign_in_as(@admin)
    get review_unified_reviews_path(stats: "1")

    assert_response :success
    assert_select "tr" do
      assert_select "td", text: @reviewer.display_name
    end
  end
end
