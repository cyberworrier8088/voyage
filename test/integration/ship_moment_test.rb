# frozen_string_literal: true

require "test_helper"

class ShipMomentTest < ActionDispatch::IntegrationTest
  # --- The outcome ---------------------------------------------------------

  # The whole safety argument for the sequence: it is a visual arrangement laid
  # over content that is already complete. With no JavaScript at all, every
  # beat is in the response.
  test "every beat is in the HTML before anything runs" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_response :success
    assert_select ".outcome"
    assert_select ".outcome__step", minimum: 3
    assert_select "body", text: /Shipped\./
    assert_select "body", text: /coins/
    assert_select "body", text: /First Light/, message: "the badge it earned is on the page"
  end

  # The card is two things with two lifetimes. The verdict and the act are the
  # page; the coins are news, and news is read once.
  test "the coins land on the first visit and not on the ones after it" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome .tally", message: "the coins are on the arrival"
    assert_select ".outcome__skip"

    get project_path(project)

    assert_select ".outcome .tally", count: 0, message: "the coins are spent news"
    assert_select ".outcome__skip", count: 0, message: "and there is nothing left to skip"
    assert_select "a[href=?]", new_project_path, message: "the next act stays"
  end

  # The strip at the top of the page already carries the status and what to do
  # about it, so the card does not say it a second time on the way past.
  test "the verdict headline is on the arrival and not after it" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "The demo link opens a 404.")
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome h2", text: "Rejected."

    get project_path(project)

    assert_select ".outcome h2", count: 0, message: "the headline goes"
    assert_select "body", text: /The demo link opens a 404\./,
                  message: "the reviewer's own words stay"
  end

  # Nothing left to say means no card: the act keeps the heading that names it.
  test "a waiting submission falls back to the plain next act" do
    project = create_shipped_project
    sign_in_as(project.user)
    get project_path(project)

    get project_path(project)

    assert_select ".outcome", count: 0
    assert_select "body", text: /What to do next/
  end

  # A second piece of news on the same submission is news again.
  test "a later act celebrates on its own arrival" do
    project = create_shipped_project
    sign_in_as(project.user)
    get project_path(project)
    get project_path(project)

    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    get project_path(project)

    assert_select ".outcome .tally", message: "the approval is its own arrival"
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

    assert_select "[data-action=?]", "outcome#skip"
  end

  # Nothing about the outcome may be a dialog. The sidebar's rooms stopped being
  # modals for a reason and the loudest moment on the site is not where that
  # gets undone.
  test "it is a panel on the page and not a dialog" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "dialog", count: 0
    assert_select "[aria-modal]", count: 0
  end

  test "a draft gets no outcome, because nobody has seen it" do
    project = create_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome", count: 0
  end

  # The outcome is the only thing on this page that strikes, sparks or
  # chimes. There used to be a second one on the status strip, firing as the
  # page arrived; it went with every other entrance.
  test "nothing else on the page fires a moment of its own" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome"
    assert_select "[data-controller~=impact]", count: 0
  end

  # --- The rejection path ---------------------------------------------------

  test "a rejection shows the reason and the way back" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    sign_in_as(project.user)

    get project_path(project)

    assert_response :success
    assert_select "body", text: /Rejected\./
    assert_select "body", text: /The demo link 404s\./
    # Nothing is paid here. The coins are on the reship, which is the work the
    # verdict asked for.
    assert_select "a[href=?]", edit_project_path(project)
  end

  # A rejection is a step, not an error. `card-warning` is what this app puts
  # round a locked round and a validation failure, and wrapping "your work came
  # back" in it says the submission is broken.
  test "a rejection is not dressed as an error" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Nearly there.")
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome.card-warning", count: 0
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

      # The act itself, not the panel heading: under a verdict it is drawn bare
      # inside the outcome card and has no heading of its own.
      assert_select "a[href=?]", new_project_path, { count: 1 },
                    "#{project.status} dead-ends"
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

  # No service-level promise exists, so nothing may imply one until the
  # measurement supports it.
  test "with nothing decided yet it quotes no wait at all" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_no_match(/have been decided about/, response.body)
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
