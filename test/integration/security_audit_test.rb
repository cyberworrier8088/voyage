# frozen_string_literal: true

require "test_helper"

class SecurityAuditTest < ActionDispatch::IntegrationTest
  ARTIFACTS = Rails.root.join("tmp/screenshots/security-audit")

  setup { FileUtils.mkdir_p(ARTIFACTS) }

  test "a once-only grant that loses a race to a concurrent request pays nothing" do
    user = create_user
    # Stands in for a second request that commits the same grant between this one's check and its insert.
    original = LedgerEntry.method(:mark_the_day)
    LedgerEntry.singleton_class.send(:define_method, :mark_the_day) do |*|
      LedgerEntry.create!(user: user, kind: :onboarding_completed, coins: 3, generation: 0)
    end

    entry = LedgerEntry.grant!(user: user, kind: :onboarding_completed)

    assert_nil entry
    assert_equal 1, user.ledger_entries.onboarding_completed.count
  ensure
    LedgerEntry.singleton_class.send(:define_method, :mark_the_day, original)
    LedgerEntry.singleton_class.send(:private, :mark_the_day)
  end

  test "a fulfiller can't ship to a suspended buyer by releasing the hold first" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    buyer = create_veteran(country: "US")
    order = ShopOrder.create!(user: buyer, shop_item: item, item_name: item.name, quantity: 1, status: :placed,
                              region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
    buyer.update!(suspended_at: Time.current)
    order.hold!(actor: nil, reason: User::SUSPENDED_HOLD_REASON, announce: false)

    sign_in_as create_user(admin: true)
    post release_fulfilment_order_path(order)
    post fulfil_fulfilment_order_path(order), params: { shop_order: { external_note: "" } }

    assert_not order.reload.fulfilled?
    assert_match(/suspended/, flash[:alert])
  end

  test "re-inviting someone after deleting the invite doesn't message them again" do
    inviter = create_user(username: "hornet")
    invitee = create_user(username: "quirrel")
    create_circuit(inviter)
    sign_in_as inviter

    post circuit_invitations_path, params: { username: "quirrel" }
    first = CircuitInvitation.sole
    delete circuit_invitation_path(first)
    post circuit_invitations_path, params: { username: "quirrel" }

    assert_equal 2, CircuitInvitation.count
    assert_equal 1, invitee.notifications.count
  end

  test "a mention list notifies at most five visible people" do
    owner = create_user(username: "bramric")
    devlog = create_devlog(create_shipped_project(user: owner))
    names = %w[aa bb cc dd ee ff]
    names.each { |name| create_user(username: name) }
    hidden = create_user(username: "gg", suspended_at: Time.current)

    sign_in_as create_user(username: "cornifer")
    post devlog_comments_path(devlog), params: { body: "@gg #{names.map { "@#{it}" }.join(' ')}" }

    mentioned = Notification.mention.includes(:user).map { it.user.username }
    assert_equal %w[aa bb cc dd], mentioned.sort
    assert_empty hidden.notifications
  end

  test "a signed blob id from someone else's upload can't be attached to your devlog or project" do
    victim = create_project
    signed_id = victim.screenshot.blob.signed_id
    project = create_project(user: create_user)
    project.hackatime_links.first.update!(counted_seconds: Devlog.interval_seconds)
    sign_in_as project.user

    post project_devlogs_path(project), params: { devlog: { body: "Wired up the save button, then wrote tests for the empty state.",
                                                            media: [ signed_id ] } }
    patch project_path(project), params: { project: { screenshot: signed_id } }

    assert_not project.devlogs.sole.media.attached?
    assert_not_equal victim.screenshot.blob, project.reload.screenshot.blob
  end

  test "repo URLs with dot segments aren't sent to the GitHub API" do
    assert_nil Github::Client.parse_repo_url("https://github.com/me/pub/tree/main/../../../../user/repos")
    assert_nil Github::Client.parse_repo_url("https://github.com/../../user")
    assert_equal "docs/site", Github::Client.parse_repo_url("https://github.com/me/pub/tree/main/docs/site").subdir
  end

  test "a private repository the token can read is treated as unreadable" do
    stub_github_json("/repos/me/secret", { "full_name" => "me/secret", "private" => true, "size" => 10 })

    assert_nil Github::Client.new.repo(Github::Client.parse_repo_url("https://github.com/me/secret"))
  end

  test "the YSWS row carries the links that were approved, not ones edited before payout" do
    project = create_shipped_project(user: create_user, hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 5 * 3600)
    reviewer = create_reviewer
    project.approve!(reviewer: reviewer, message: "Nice.", justification: "Checked.",
                     hours: project.next_hour_review(reviewer: reviewer))
    review = project.reload.hour_reviews.newest_first.first
    project.update_columns(repo_url: "https://github.com/someone-else/other", demo_url: "https://other.example")

    fields = Airtable::YswsRow.for(review)

    assert_equal "https://github.com/maker/a-thing", fields["Code URL"]
    assert_equal "https://a-thing.example", fields["Playable URL"]
    assert_equal "maker", fields["GitHub Username"]
    File.write(ARTIFACTS.join("ysws_row.json"), JSON.pretty_generate(fields.except(*Airtable::YswsRow::PARTICIPANT_FIELDS.keys)))
  end

  test "an admin can't edit their own project or payout fields, or another admin's account" do
    admin = create_user(admin: true)
    other_admin = create_user(admin: true, name: "Iselda")
    project = create_project(user: admin)
    sign_in_as admin

    patch admin_project_path(project), params: { project: { title: "Renamed" } }
    assert_equal "A Thing", project.reload.title

    patch admin_user_path(admin), params: { user: { ship_override: "1", aged_out: "1", hackatime_start_on: "2020-01-01" } }
    admin.reload
    assert_not admin.ship_override?
    assert_nil admin.hackatime_start_on

    patch admin_user_path(other_admin), params: { user: { name: "Changed" } }
    assert_equal "Iselda", other_admin.reload.name
    assert_match(/super admin/, flash[:alert])
  end

  test "a huddle drop needs two verified members, not one member and a spare Slack account" do
    create_user(slack_id: "UALICE")
    huddle = SlackHuddle.create!(room_id: "R9", channel_id: "C1", thread_ts: "1.1",
                                 participants: { "UALICE" => 10.minutes.ago.iso8601, "UALT" => 10.minutes.ago.iso8601 })
    assert_not huddle.drop_eligible?

    create_user(slack_id: "UALT")
    assert huddle.drop_eligible?
  end
end
