# frozen_string_literal: true

require "test_helper"

# Ways social notifications could go wrong: an owner mentioned in a comment on their own devlog hearing about it
# twice, a mention added by editing a devlog never reaching the person, and a suspended member's comment text
# staying readable in other people's notifications.
class SocialIntegrityTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
    Notification.where(user: @owner).delete_all
    @visitor = create_user(username: "cornifer")
  end

  test "an owner mentioned in a comment on their own devlog gets one notification" do
    sign_in_as @visitor
    post devlog_comments_path(@devlog), params: { body: "Nice work @bramric, love it." }

    assert_equal 1, @owner.notifications.count
    assert @owner.notifications.sole.mention?
  end

  test "a comment made only of invisible characters is refused, but emoji joined by them still post" do
    sign_in_as @visitor
    invisible = "​⁠ ﻿‍"

    assert_no_difference -> { DevlogComment.count } do
      post devlog_comments_path(@devlog), params: { body: invisible }
    end
    assert_no_difference -> { ProfileComment.count } do
      post profile_comments_path(username: "bramric"), params: { body: invisible }
    end
    assert_empty @owner.notifications

    family = "\u{1F469}‍\u{1F467}"
    post devlog_comments_path(@devlog), params: { body: family }
    assert_equal family, DevlogComment.last.body
    File.write(Rails.root.join("tmp/screenshots/invisible_comment_refused.html"), response.body)
  end

  test "a mention added by editing a devlog is recorded and linked" do
    project = create_project(user: @owner)
    devlog = create_devlog(project)
    sign_in_as @owner
    patch project_devlog_path(project, devlog),
          params: { devlog: { body: "Rewrote the ledger wiring after review, thanks to @cornifer for the help." } }

    assert_equal [ @visitor ], devlog.reload.mentioned_users
    assert @visitor.notifications.sole.mention?

    patch project_devlog_path(project, devlog),
          params: { devlog: { body: "Rewrote the ledger wiring after review, thanks again to @cornifer for the help." } }
    assert_equal 1, @visitor.notifications.count
  end

  test "editing a devlog with new names each time mentions at most five people in total" do
    names = %w[alpha bravo charlie delta echo foxtrot golf hotel india juliet]
    names.each { |name| create_user(username: name) }
    project = create_project(user: @owner)
    devlog = create_devlog(project)
    sign_in_as @owner

    names.each_slice(5).with_index do |batch, round|
      patch project_devlog_path(project, devlog),
            params: { devlog: { body: "Round #{round} of ledger fixes, thanks #{batch.map { "@#{_1}" }.join(' ')}." } }
    end

    assert_equal 5, Mention.where(mentioner: devlog).count
    assert_equal 5, Notification.where(kind: :mention, subject: devlog).count
    File.write(Rails.root.join("tmp/screenshots/mention_cap_per_devlog.txt"),
               Mention.where(mentioner: devlog).map { _1.mentionable.username }.sort.join("\n"))
  end

  test "a suspended member's comment drops out of the owner's notifications" do
    sign_in_as @visitor
    post devlog_comments_path(@devlog), params: { body: "Something nasty about the ledger." }
    @visitor.suspend!(reason: "abuse")

    sign_in_as @owner
    get notifications_path
    assert_response :success
    assert_no_match(/Something nasty/, response.body)
    File.write(Rails.root.join("tmp/screenshots/notifications_suspended_author.html"), response.body)
  end
end
