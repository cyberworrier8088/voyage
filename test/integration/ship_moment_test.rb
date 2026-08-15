# frozen_string_literal: true

require "test_helper"

class ShipMomentTest < ActionDispatch::IntegrationTest
  # --- The ceremony ---------------------------------------------------------

  # The whole safety argument for the sequence: it is a visual arrangement laid
  # over content that is already complete. With no JavaScript at all, every
  # beat is in the response.
  test "every beat is in the HTML before anything runs" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_response :success
    assert_select ".ceremony"
    assert_select ".ceremony__step", minimum: 3
    assert_select "body", text: /Shipped\./
    assert_select "body", text: /coins/
    assert_select "body", text: /First Light/, message: "the badge it earned is on the page"
  end

  test "the outcome is in a live region as one sentence" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "[role=status]", text: /Shipped\..*coins/m
  end

  test "the sequence is skippable and says so" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "[data-action=?]", "ceremony#skip"
  end

  # Nothing about the ceremony may be a dialog. The rail's rooms stopped being
  # modals for a reason and the loudest moment on the site is not where that
  # gets undone.
  test "it is a panel on the page and not a dialog" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "dialog", count: 0
    assert_select "[aria-modal]", count: 0
  end

  test "a draft gets no ceremony, because nobody has seen it" do
    project = create_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".ceremony", count: 0
  end

  # The ceremony is the only thing on this page that strikes, sparks or
  # chimes. There used to be a second one on the status strip, firing as the
  # page arrived; it went with every other entrance.
  test "nothing else on the page fires a moment of its own" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".ceremony"
    assert_select "[data-controller~=impact]", count: 0
  end

  # --- The rejection path ---------------------------------------------------

  test "a rejection shows the reason, what it earned, and the way back" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    sign_in_as(project.user)

    get project_path(project)

    assert_response :success
    assert_select "body", text: /Sent back\./
    assert_select "body", text: /The demo link 404s\./
    # The award is the point: "nothing you did counted" is not true, and the
    # page carrying the bad news is where the true version belongs.
    assert_select "body", text: /#{Award::ACTS['revised'].first} coins/
    assert_select "a[href=?]", edit_project_path(project)
  end

  # A rejection is a step, not an error. `plate-warning` is what this app puts
  # round a locked round and a validation failure, and wrapping "your work came
  # back" in it says the submission is broken.
  test "a rejection is not dressed as an error" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Nearly there.")
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".ceremony.plate-warning", count: 0
    assert_no_match(/\b(failed|invalid|error|rejected by)\b/i, response.body)
  end

  # --- Never a dead end -----------------------------------------------------

  test "every state of a submission offers exactly one next act" do
    user = create_user
    waiting = create_shipped_project(user: user)
    approved = create_shipped_project(user: user)
    approved.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    sign_in_as(user)

    [ waiting, approved.reload ].each do |project|
      get project_path(project)

      assert_select "body", text: /What to do next/, message: "#{project.status} dead-ends"
      assert_select "a[href=?]", new_project_path
    end
  end

  test "a locked round offers nothing rather than a button that will refuse" do
    project = create_shipped_project
    Setting.current.update!(submissions_locked: true)
    sign_in_as(project.user)

    get project_path(project)

    assert_select "body", text: /What to do next/, count: 0
  end

  # --- The wait, made legible -----------------------------------------------

  test "a waiting submission says where it is and what happens next" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "body", text: /Where it stands/
    assert_select "body", text: /With a reviewer/
    assert_select "body", text: /reads it and writes back either way/
  end

  # No service-level promise exists, so nothing may imply one until the
  # measurement supports it.
  test "with nothing decided yet it quotes no wait at all" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_no_match(/have been decided about/, response.body)
  end

  test "with enough decided it quotes the measured wait as history" do
    Reviews::Pace::MINIMUM.times do
      other = create_shipped_project
      other.reject!(reviewer: create_reviewer, reason: "Not yet.")
      other.update_column(:shipped_at, other.events.where(kind: :rejected).last.created_at - 2.hours)
    end

    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "body", text: /have been decided about about 2 hours after shipping/
    assert_select "body", text: /not a promise/
  end

  # "Don't say what arrives at the end". Nobody has decided this submission's
  # verdict and the page must not sound as though somebody has.
  test "nothing on the page predicts the verdict" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_no_match(/you will be approved|once approved|when it is approved/i, response.body)
  end
end
