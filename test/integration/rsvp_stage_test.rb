# frozen_string_literal: true

require "test_helper"

class RsvpStageTest < ActionDispatch::IntegrationTest
  setup { Setting.current.update!(launch_stage: "rsvp") }

  test "the home page takes an RSVP and every other page sends visitors back to it" do
    get root_path
    assert_response :success
    assert_select "form[action=?]", rsvp_path
    assert_select "form[action=?]", start_onboarding_path, count: 0
    assert_select "a[href=?]", doc_path("what-is-voyage"), count: 0

    [ feed_path, shop_path, overview_path, doc_path("what-is-voyage") ].each do |path|
      get path
      assert_redirected_to root_path, "#{path} is reachable in the RSVP stage"
    end

    post start_onboarding_path, params: { email: "orpheus@example.com" }
    assert_redirected_to root_path
  end

  test "the home page answers a JSON request with 406 in both launch stages" do
    get root_path, headers: { "Accept" => "application/json" }
    assert_response :not_acceptable

    Setting.current.update!(launch_stage: "live")
    get root_path, headers: { "Accept" => "application/json" }
    assert_response :not_acceptable
  end

  test "the home page deals a new random avatar on each load until the visitor RSVPs" do
    avatar_on_page = lambda do
      get root_path
      css_select("input[name^='avatar[']").filter_map do |input|
        "#{input['name']}=#{input['value']}" if input["type"] == "hidden" || input["checked"]
      end
    end

    dealt = Array.new(5) { avatar_on_page.() }
    assert_operator dealt.uniq.size, :>, 1
    dealt.each { |fields| assert_includes Avatar::PALETTE.keys, fields.find { it.start_with?("avatar[body_color]=") }.split("=").last }

    post rsvp_path, params: { email: "orpheus@example.com", avatar: { mouth: "3", body_color: "123456" } }
    assert_equal avatar_on_page.(), avatar_on_page.()
    assert_includes avatar_on_page.(), "avatar[body_color]=123456"
    File.write(Rails.root.join("tmp/screenshots/rsvp-random-avatar.txt"), dealt.map { it.join("&") }.join("\n"))
  end

  test "an RSVP stores the email and the avatar once" do
    post rsvp_path, params: { email: " Orpheus@Example.com ", avatar: { headwear: [ "1" ], mouth: "3" } }
    assert_redirected_to root_path
    follow_redirect!
    assert_select ".landing-rsvp__done", text: /orpheus@example\.com/
    File.write(Rails.root.join("tmp/screenshots/rsvp-done-email.html"), response.body)

    rsvp = Rsvp.sole
    assert_equal "orpheus@example.com", rsvp.email
    assert_equal [ "1" ], rsvp.avatar_parts["headwear"]

    post rsvp_path, params: { email: "ORPHEUS@example.com" }
    assert_redirected_to root_path
    assert_equal 1, Rsvp.count
  end

  test "an admin sees how many people have RSVPed" do
    Setting.current.update!(launch_stage: "live")
    sign_in_as(create_user(role: :super_admin))
    Setting.current.update!(launch_stage: "rsvp")
    Rsvp.record!("orpheus@example.com", {})
    travel_to(2.days.ago) { Rsvp.record!("heidi@example.com", {}) }

    get admin_root_path
    assert_response :success
    File.write(Rails.root.join("tmp/screenshots/admin_rsvp_count.html"), response.body)
    assert_select "dt", text: "RSVPs"
    assert_select "dt + dd", text: "2"
    assert_select "dd", text: "1 today"
    assert_select "a[href=?]", admin_rsvps_path
  end

  test "an admin lists RSVPs newest first and sees which have signed in" do
    Setting.current.update!(launch_stage: "live")
    sign_in_as(create_user(role: :super_admin))
    Setting.current.update!(launch_stage: "rsvp")
    travel_to(2.days.ago) { Rsvp.record!("heidi@example.com", {}) }
    Rsvp.record!("orpheus@example.com", {})
    member = create_user(email: "Heidi@Example.com")

    get admin_rsvps_path
    assert_response :success
    File.write(Rails.root.join("tmp/screenshots/admin_rsvps.html"), response.body)
    assert_equal %w[orpheus@example.com heidi@example.com], css_select("td.rsvp-email").map { it.text.strip }
    assert_select "a[href=?]", admin_user_path(member), text: member.display_name
  end

  test "a member is not given a sign-up date in Loops until launch" do
    member = create_user
    column = Airtable::Schema.loops_column(Airtable::Schema::SIGN_UP_PROPERTY)

    assert_nil Airtable::UserRow.for(member)[column]

    Setting.current.update!(launch_stage: "live")
    assert_equal member.created_at.utc.iso8601, Airtable::UserRow.for(member)[column]
  end

  test "a signed-in member is sent back to the RSVP page from every other page" do
    Setting.current.update!(launch_stage: "live")
    sign_in_as(create_user)
    Setting.current.update!(launch_stage: "rsvp")

    samples = { step: Onboarding::STEPS.first, provider: "hack_club", username: "orpheus" }
    checked = Rails.application.routes.routes.filter_map do |route|
      controller, action = route.defaults.values_at(:controller, :action)
      next unless route.verb == "GET" && "#{controller.to_s.camelize}Controller".safe_constantize.try(:<, ApplicationController)
      next if controller.in?(%w[sessions rsvps]) || [ controller, action ] == %w[home show]

      path = route.path.spec.to_s.gsub(/\([^()]*\)/, "").gsub(/[:*](\w+)/) { samples.fetch(Regexp.last_match(1).to_sym, "1") }
      get path
      assert_redirected_to root_path, "#{path} (#{controller}##{action}) is reachable in the RSVP stage"
      path
    end
    assert_operator checked.size, :>, 50
  end

  test "an RSVP is sent to Airtable once" do
    Rails.application.config.airtable.pat = "pat-test"
    Rails.application.config.airtable.base_id = "appTest"
    url = airtable_records_url(Airtable::Schema.rsvps_table)
    stub_airtable(url, { records: [] })

    perform_enqueued_jobs do
      post rsvp_path, params: { email: "Orpheus@Example.com" }
      post rsvp_path, params: { email: "orpheus@example.com" }
    end

    body = nil
    assert_requested(:patch, url, times: 1) { |request| body = request.body }
    at = Rsvp.sole.created_at.utc.iso8601
    assert_equal({ "Email" => "orpheus@example.com", "RSVPed At" => at, "Loops - voyageRsvpAt" => at },
                 JSON.parse(body).dig("records", 0, "fields"))
    Rails.root.join("tmp/screenshots").mkpath
    File.write(Rails.root.join("tmp/screenshots/rsvp-airtable-request.json"), body)
  ensure
    Rails.application.config.airtable.pat = nil
    Rails.application.config.airtable.base_id = nil
  end

  test "an RSVP keeps the reward headwear picked before launch" do
    layer, name = Rsvp::REWARD.split("/")
    post rsvp_path, params: { email: "orpheus@example.com", avatar: { layer => name } }

    assert_equal [ name ], Rsvp.sole.avatar_parts[layer]
  end

  test "a visitor can't download or RSVP with prize parts other than the RSVP reward" do
    get avatar_rsvp_path, params: { avatar: { mouth: "3" } }
    plain = response.body
    get avatar_rsvp_path, params: { avatar: { mouth: "3", headwear: [ "17" ], neckwear: [ "4" ] } }
    assert_equal plain, response.body
    File.binwrite(Rails.root.join("tmp/screenshots/rsvp-avatar-locked-dropped.png"), response.body)

    post rsvp_path, params: { email: "hornet@example.com", avatar: { headwear: [ "17", Rsvp.reward_name ] } }
    assert_equal [ Rsvp.reward_name ], Rsvp.sole.avatar_parts["headwear"]
  end

  test "a visitor downloads their avatar with the overlay before RSVPing" do
    get avatar_rsvp_path, params: { avatar: { Rsvp.reward_layer => Rsvp.reward_name, mouth: "3" } }

    assert_response :success
    assert_equal "image/png", response.media_type
    assert_match(/attachment; filename="voyage-avatar.png"/, response.headers["Content-Disposition"])
    assert response.body.start_with?("\x89PNG".b)
    File.binwrite(Rails.root.join("tmp/screenshots/rsvp-avatar-download.png"), response.body)
  end

  test "a bad email is rejected" do
    post rsvp_path, params: { email: "not-an-email" }

    assert_redirected_to root_path
    assert_equal "That email doesn't look right. Check it and try again.", flash[:alert]
    assert_equal 0, Rsvp.count
  end

  test "a member signing in is turned away without an account being made" do
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: "ident!new", email: "new@example.com", name: "New")

    assert_no_difference -> { User.count } do
      get "/auth/hack_club/callback"
    end
    assert_redirected_to root_path
    assert_nil session[:user_id]
  end

  test "a member already signed in is sent to the RSVP page" do
    Setting.current.update!(launch_stage: "live")
    user = sign_in_as(create_user)
    assert_equal user.id, session[:user_id]
    Setting.current.update!(launch_stage: "rsvp")

    get feed_path
    assert_redirected_to root_path
    follow_redirect!
    assert_select "form[action=?]", rsvp_path
  end

  test "a plain admin can't change the launch stage" do
    sign_in_as(create_user(admin: true))

    get admin_config_path
    assert_response :success
    assert_select "select[name=?]", "setting[launch_stage]", count: 0

    patch admin_settings_path, params: { setting: { launch_stage: "live" } }
    assert_redirected_to admin_config_path
    assert_match(/super admin/, flash[:alert])
    assert_equal "rsvp", Setting.current.reload.launch_stage
  end

  test "an admin viewing as a member keeps the site and can stop" do
    member = create_user
    sign_in_as(create_user(admin: true))
    post admin_user_impersonation_path(member)

    get feed_path
    assert_response :success

    delete impersonation_path
    assert_redirected_to admin_user_path(member)
  end

  test "a super admin signs in and opens Voyage from the config page" do
    admin = create_user(role: :super_admin)
    sign_in_as(admin)
    assert_equal admin.id, session[:user_id]

    get admin_config_path
    assert_response :success

    patch admin_settings_path, params: { setting: { launch_stage: "live" } }
    assert_redirected_to admin_config_path
    assert_equal "live", Setting.current.reload.launch_stage

    get feed_path
    assert_response :success
  end

  test "RSVPs are closed once Voyage is live" do
    Setting.current.update!(launch_stage: "live")

    post rsvp_path, params: { email: "late@example.com" }

    assert_redirected_to root_path
    assert_equal 0, Rsvp.count
  end

  test "signing in after launch unlocks the reward for an RSVP email, once" do
    Rsvp.create!(email: "early@example.com", avatar_parts: Avatar.random)
    Setting.current.update!(launch_stage: "live")
    user = create_user(email: "Early@Example.com")

    sign_in_as(user)
    delete sign_out_path
    sign_in_as(user)

    unlock = user.unlocks.sole
    assert_equal [ "avatar_part", Rsvp::REWARD ], [ unlock.kind, unlock.key ]
    assert_kind_of Rsvp, unlock.source
  end

  test "signing in without an RSVP unlocks nothing" do
    Setting.current.update!(launch_stage: "live")
    user = create_user

    sign_in_as(user)

    assert_empty user.unlocks
  end
end
