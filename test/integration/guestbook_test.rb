# frozen_string_literal: true

require "test_helper"

class GuestbookTest < ActionDispatch::IntegrationTest
  setup do
    @page = create_user(username: "bramric")
    @visitor = create_user(username: "cornifer")
  end

  test "a visitor sticks a base sticker where they dropped it and a stranger sees it with the placer and time" do
    sign_in_as(@visitor)
    post guestbook_stickers_path(username: "bramric"), params: { kind: "yay", x: "0.25", y: "0.6", rotation: "-7" }

    sticker = @page.guestbook_stickers.sole
    assert_equal [ "yay", 0.25, 0.6, -7 ], [ sticker.kind, sticker.x.to_f, sticker.y.to_f, sticker.rotation ]
    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart", x: "0.5", y: "0.5" }
    assert_equal [ "@cornifer put stickers in your guestbook." ], @page.notifications.pluck(:title)

    reset!
    get profile_path("bramric")

    assert_select "#guestbook .guestbook__sticker[style*='--x: 0.25;'][style*='--y: 0.6;'][style*='--tilt: -7deg;']" do
      assert_select "a.guestbook__art[href='/u/cornifer'] img[src='/emotes/yay.gif']"
      assert_select ".guestbook__tip", text: "@cornifer · #{sticker.created_at.strftime('%-d %b %Y, %H:%M')}"
      assert_select ".guestbook__rotate", count: 0
    end
    assert_select "#guestbook .guestbook__tray", count: 0
  end

  test "the owner sticks stickers in their own guestbook without being notified" do
    sign_in_as(@page)
    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart", x: "0.5", y: "0.5" }

    assert_equal "heart", @page.guestbook_stickers.sole.kind
    assert_empty @page.notifications
  end

  test "the tray holds one of each sticker per guestbook, with specials only once granted" do
    sign_in_as(@visitor)
    get profile_path("bramric")
    assert_select "#guestbook .guestbook__tray-sticker", count: 3
    assert_select "#guestbook .guestbook__tray-sticker[data-kind=avatar] img[src=?]", @visitor.portrait_url
    assert_select "#guestbook .guestbook__tray-sticker[data-kind=heart]:not([disabled])"
    assert_select "#guestbook .guestbook__tray-sticker[data-kind=upvote]", count: 0

    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart", x: "0.5", y: "0.5" }
    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart", x: "0.1", y: "0.1" }
    assert_equal 1, @page.guestbook_stickers.count
    assert_equal "Kind is already on this page", flash[:alert]

    post guestbook_stickers_path(username: "bramric"), params: { kind: "cassette", x: "0.5", y: "0.5" }
    assert_equal 1, @page.guestbook_stickers.count
    assert_equal "You don't have that sticker.", flash[:alert]

    @visitor.sticker_grants.create!(key: "cassette")
    get profile_path("bramric")
    assert_select "#guestbook .guestbook__tray-sticker", count: 4
    assert_select "#guestbook .guestbook__tray-sticker.is-used[data-kind=heart][disabled]"

    post guestbook_stickers_path(username: "bramric"), params: { kind: "cassette", x: "0.5", y: "0.5" }
    assert_equal %w[cassette heart], @page.guestbook_stickers.pluck(:kind).sort
  end

  test "a placer moves and turns their own sticker but nobody else's" do
    mine = GuestbookSticker.create!(user: @page, placer: @visitor, kind: "yay", x: 0.5, y: 0.5)
    theirs = GuestbookSticker.create!(user: @page, placer: create_user(username: "iselda"), kind: "yay", x: 0.5, y: 0.5)
    sign_in_as(@visitor)

    patch guestbook_sticker_path(mine, username: "bramric"), params: { x: "0.8", y: "0.2", rotation: "200" }
    assert_response :no_content
    assert_equal [ 0.8, 0.2, -160 ], mine.reload.then { [ it.x.to_f, it.y.to_f, it.rotation ] }

    patch guestbook_sticker_path(theirs, username: "bramric"), params: { x: "0.8", y: "0.2" }
    assert_response :not_found
    assert_equal 0.5, theirs.reload.x.to_f

    get profile_path("bramric")
    assert_select "#guestbook .guestbook__sticker.is-mine[data-url=?]", guestbook_sticker_path(mine, username: "bramric"), count: 1
    assert_select "#guestbook .guestbook__sticker.is-mine .guestbook__rotate", count: 1
    assert_select "#guestbook .guestbook__sticker:not(.is-mine)[data-url]", count: 0
  end

  test "a placer removes their sticker and can place it again, the owner removes any, a stranger none" do
    mine = GuestbookSticker.create!(user: @page, placer: @visitor, kind: "heart", x: 0.5, y: 0.5)
    theirs = GuestbookSticker.create!(user: @page, placer: create_user(username: "iselda"), kind: "yay", x: 0.5, y: 0.5)
    sign_in_as(@visitor)

    get profile_path("bramric")
    assert_select "#guestbook .guestbook__sticker .guestbook__remove", count: 1
    assert_select "#guestbook .guestbook__tray-sticker[data-kind=heart][disabled]"

    delete guestbook_sticker_path(theirs, username: "bramric")
    assert_response :not_found
    assert GuestbookSticker.exists?(theirs.id)

    delete guestbook_sticker_path(mine, username: "bramric")
    assert_redirected_to profile_path("bramric", anchor: "guestbook")
    assert_not GuestbookSticker.exists?(mine.id)

    get profile_path("bramric")
    assert_select "#guestbook .guestbook__tray-sticker[data-kind=heart]:not([disabled])"
    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart", x: "0.3", y: "0.3" }, as: :turbo_stream
    assert_equal %w[heart yay], @page.guestbook_stickers.pluck(:kind).sort
    assert_select "turbo-stream[action=replace][target=guestbook] template" do
      assert_select ".guestbook__sticker", count: 2
      assert_select ".guestbook__tray-sticker[data-kind=heart][disabled]"
    end

    reset!
    sign_in_as(@page)
    get profile_path("bramric")
    assert_select "#guestbook .guestbook__sticker .guestbook__remove", count: 2
    delete guestbook_sticker_path(theirs, username: "bramric")
    assert_not GuestbookSticker.exists?(theirs.id)
  end

  test "a drop near the edge is pulled in and a missing position is given one" do
    sign_in_as(@visitor)
    post guestbook_stickers_path(username: "bramric"), params: { kind: "yay", x: "1.4", y: "-3" }
    assert_equal [ 0.92, 0.08 ], @page.guestbook_stickers.sole.then { [ it.x.to_f, it.y.to_f ] }

    post guestbook_stickers_path(username: "bramric"), params: { kind: "heart" }
    sticker = @page.guestbook_stickers.find_by!(kind: "heart")
    assert_includes 0.08..0.92, sticker.x.to_f
    assert_equal 0, sticker.rotation
  end

  test "a signed-out reader can't stick and a hidden profile can't be stuck to" do
    post guestbook_stickers_path(username: "bramric"), params: { kind: "yay", x: "0.5", y: "0.5" }
    assert_response :redirect
    assert_empty @page.guestbook_stickers

    @page.update_column(:suspended_at, Time.current)
    sign_in_as(@visitor)
    post guestbook_stickers_path(username: "bramric"), params: { kind: "yay", x: "0.5", y: "0.5" }
    assert_response :not_found
    assert_empty @page.guestbook_stickers
  end

  test "a suspended placer's stickers are left off the page" do
    GuestbookSticker.create!(user: @page, placer: @visitor, kind: "yay", x: 0.5, y: 0.5)
    @visitor.update_column(:suspended_at, Time.current)

    get profile_path("bramric")

    assert_select "#guestbook .guestbook__sticker", count: 0
  end

  test "finishing a campaign with a sticker reward puts it in the tray once" do
    campaign = Campaign.create!(title: "Dunes", description: "d", region_id: WorldMap::STATES.first["id"],
                                reward_sticker: "voyage-red")
    enrollment = CampaignEnrollment.create!(campaign: campaign, user: @visitor, started_at: Time.current)

    Campaigns::Progress.reward!(enrollment)
    Campaigns::Progress.reward!(enrollment)

    grant = @visitor.sticker_grants.sole
    assert_equal [ "voyage-red", campaign ], [ grant.key, grant.source ]
  end

  test "an admin gives and takes back a special sticker" do
    admin = create_user(admin: true, username: "warden")
    sign_in_as(admin)

    post admin_user_sticker_grants_path(@visitor), params: { grant: { key: "cassette" } }
    grant = @visitor.sticker_grants.sole
    assert_equal [ "cassette", admin ], [ grant.key, grant.actor ]
    assert AdminAction.exists?(actor: admin, target: @visitor, action: "user.sticker_granted")

    post admin_user_sticker_grants_path(@visitor), params: { grant: { key: "nonsense" } }
    assert_equal 1, @visitor.sticker_grants.count

    get admin_user_path(@visitor)
    assert_select "form[action=?] select option[value=cassette]", admin_user_sticker_grants_path(@visitor), count: 0
    assert_select "form[action=?] select option[value=log-on]", admin_user_sticker_grants_path(@visitor)

    delete admin_user_sticker_grant_path(@visitor, grant)
    assert_empty @visitor.sticker_grants.reload
  end
end
