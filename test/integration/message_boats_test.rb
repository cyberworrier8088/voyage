# frozen_string_literal: true

require "test_helper"

# Ways a boat could be abused: launched without the flags, without an owned boat or twice from one
# owned boat; a second boat while one is afloat or inside the 24 hours; a message over 280 characters, with
# markup, hidden characters or a blocked word; a place or area the browser made up; an area past its
# capacity; likes on your own boat, repeated likes, or likes that pay coins or count for quests; a report
# that hides a boat; a suspended author's boat staying on the map; removal by a stranger; a refund on removal.
class MessageBoatsTest < ActionDispatch::IntegrationTest
  BODIES = Rails.root.join("tmp/screenshots/message-boats")

  setup do
    Flipper.enable(:fairgrounds)
    Flipper.enable(:silver_shells)
    @author = create_user(username: "author")
    give_shells(@author, 100)
    give_boat(@author)
    sign_in_as(@author)
    FileUtils.mkdir_p(BODIES)
  end

  teardown do
    Flipper.disable(:fairgrounds)
    Flipper.disable(:silver_shells)
  end

  test "with the fairgrounds flag off, the launch form, the boats and the endpoints are hidden" do
    boat = launch_as(create_user(username: "other"))
    Flipper.disable(:fairgrounds)

    get overview_path
    assert_response :success
    assert_select "form[action=?]", message_boats_path, count: 0
    assert_select "[data-controller~=message-boats]", count: 0
    assert_not_includes response.body, boat.body

    get map_region_path("arcade")
    assert_response :not_found
    post message_boats_path, params: { body: "hello", area: "south" }
    assert_response :not_found
    post like_message_boat_path(boat)
    assert_response :not_found
    assert_equal 0, boat.reload.likes_count
  end

  test "without the silver shells flag, boats show but can't be bought" do
    Flipper.disable(:silver_shells)

    get map_region_path("arcade")
    assert_response :success
    assert_select "form[action=?]", message_boats_path, count: 0

    post message_boats_path, params: { body: "hello", area: "south" }
    assert_response :not_found
    assert_empty MessageBoat.all
  end

  test "a launch uses one owned boat, charges no shells and puts the boat on the map for five days" do
    get map_region_path("boatyard")
    assert_response :not_found
    get map_region_path("arcade")
    assert_select "#arcade-panel-boats form[action=?]", message_boats_path
    File.write(BODIES.join("boats-tab.html"), response.body)

    freeze_time do
      post message_boats_path, params: { body: "  <b>hel\u200blo</b>\nworld  ", area: "south" }
      assert_redirected_to overview_path

      boat = @author.message_boats.sole
      assert_equal "<b>hello</b> world", boat.body
      assert_equal 5.days.from_now, boat.expires_at
      assert_equal 0, @author.reload.message_boats_owned
      assert_equal 100, @author.shells
    end

    post message_boats_path, params: { body: "again", area: "south" }
    assert_redirected_to map_region_path("arcade", show: "arcade-panel-boats")
    assert_equal "You already have a boat on the water.", flash[:alert]
    assert_equal 0, @author.reload.message_boats_owned

    get overview_path
    payload = JSON.parse(css_select("[data-message-boats-boats-value]").first["data-message-boats-boats-value"])
    assert_equal [ "<b>hello</b> world", "@author", true ], payload.fetch("south").sole.values_at("body", "author", "mine")
    assert_not_includes response.body, "<b>hello</b>"
    File.write(BODIES.join("boats.json"), JSON.pretty_generate(payload))
  end

  test "a launch is refused without an owned boat, inside 24 hours, for bad text or a made-up area" do
    refusals = {
      { body: "", area: "south" } => "Message is empty.",
      { body: "a" * 281, area: "south" } => "Message is longer than 280 characters.",
      { body: "you #{MessageBoat::BLOCKED_WORDS.first}", area: "south" } => "Message has a word that isn't allowed.",
      { body: "hello", area: "lighthouse" } => "Area isn't on the map.",
      { body: "hello", area: "south", x: 800, y: 600 } => nil
    }
    refusals.each do |params, alert|
      post message_boats_path, params: params
      next if alert.nil?

      assert_equal alert, flash[:alert], params.inspect
      assert_empty MessageBoat.all
    end
    boat = @author.message_boats.sole
    assert_includes WorldMap::BOAT_AREAS["south"][:places], boat_place(boat)

    boat.remove!(by: @author)
    assert_equal 0, @author.reload.message_boats_owned
    travel_to 2.minutes.from_now
    post message_boats_path, params: { body: "second", area: "south" }
    assert_equal "You can launch one boat every 24 hours.", flash[:alert]

    travel_to 25.hours.from_now
    post message_boats_path, params: { body: "second", area: "south" }
    assert_equal "You don't have a message boat to launch.", flash[:alert]
    assert_equal 1, MessageBoat.count
    assert_equal 100, @author.shells
  end

  test "two launches at once use one owned boat once" do
    results = 2.times.map do |i|
      Thread.new do
        MessageBoat.launch!(user: User.find(@author.id), body: "boat #{i}", area: "south")
      rescue MessageBoat::Refused => refusal
        refusal
      end
    end.map(&:value)

    assert_equal 1, results.grep(MessageBoat).size
    assert_equal 1, MessageBoat.count
    assert_equal 0, @author.reload.message_boats_owned
  end

  test "a full area refuses another boat" do
    stub_const(MessageBoat, :AREA_CAPACITY, 1) do
      launch_as(create_user(username: "first"), area: "southeast")
      post message_boats_path, params: { body: "hello", area: "southeast" }
      assert_equal "That area is full. Pick another one.", flash[:alert]
      assert_equal 1, @author.reload.message_boats_owned

      follow_redirect!
      assert_select "select[name=area] option[value=southeast][disabled]"
      assert_select "textarea[name=body]", text: "hello"
    end
  end

  test "likes count once each, never on your own boat, and pay nothing" do
    boat = launch_as(@author)
    post like_message_boat_path(boat), as: :json
    assert_response :unprocessable_content

    reader = create_user(username: "reader")
    sign_in_as(reader)
    2.times { post like_message_boat_path(boat), as: :json }
    assert_equal({ "liked" => true, "likes" => 1 }, response.parsed_body)
    assert_equal 0, Like.count
    assert_equal 0, reader.ledger_entries.count + @author.ledger_entries.count
    assert_equal boat.expires_at, boat.reload.expires_at

    delete like_message_boat_path(boat), as: :json
    assert_equal({ "liked" => false, "likes" => 0 }, response.parsed_body)
  end

  test "a report lists the boat for staff and leaves it on the map" do
    boat = launch_as(@author)
    reader = create_user(username: "reader")
    sign_in_as(reader)
    2.times { post report_message_boat_path(boat) }
    assert_response :no_content
    assert_equal 1, boat.reports.count
    assert_includes MessageBoat.shown, boat

    delete message_boat_path(boat)
    assert_response :forbidden

    sign_in_as(create_user(admin: true, username: "keeper"))
    get admin_message_boats_path
    assert_response :success
    assert_select "td", text: boat.body
    File.write(BODIES.join("admin.html"), response.body)

    delete admin_message_boat_path(boat)
    assert_redirected_to admin_message_boats_path
    assert_not_includes MessageBoat.shown, boat
    assert_equal "message_boat.removed", AdminAction.last.action
    assert_equal 0, @author.reload.message_boats_owned
  end

  test "expired boats and a suspended author's boats leave the map" do
    boat = launch_as(@author)
    other = launch_as(create_user(username: "other"))
    other.user.update!(suspended_at: Time.current)
    assert_equal [ boat ], MessageBoat.shown.to_a

    banned = create_user(username: "banned", hackatime_trust_level: User::HACKATIME_BANNED_LEVEL)
    give_boat(banned)
    refusal = assert_raises(MessageBoat::Refused) { MessageBoat.launch!(user: banned, body: "hello", area: "south") }
    assert_equal "Only members who can earn rewards can launch a boat.", refusal.message
    assert_equal 1, banned.reload.message_boats_owned

    travel 5.days + 1.minute do
      assert_empty MessageBoat.shown
      post like_message_boat_path(boat), as: :json
      assert_response :not_found
    end
  end

  private

  def give_shells(user, amount)
    ShellEntry.create!(user: user, kind: :arcade_reward, amount: amount, week: Quests::Weekly.week_of(Time.current))
  end

  def give_boat(user) = user.increment!(:message_boats_owned)

  def launch_as(user, area: "south")
    give_boat(user) if user.reload.message_boats_owned < 1
    MessageBoat.launch!(user: user, body: "ahoy from #{user.username}", area: area)
  end

  def boat_place(boat)
    WorldMap::BOAT_AREAS[boat.area][:places][MessageBoat.by_area[boat.area].index(boat)]
  end

  def stub_const(owner, name, value)
    original = owner.const_get(name)
    owner.send(:remove_const, name)
    owner.const_set(name, value)
    yield
  ensure
    owner.send(:remove_const, name)
    owner.const_set(name, original)
  end
end
