require "application_system_test_case"

# Ways a signed-in member could abuse the cable socket directly, past the map's own client: send
# frames far larger than any real command so the server buffers and parses them, or send commands
# faster than any page would to make the server do work for each one.
class CableLimitsSystemTest < ApplicationSystemTestCase
  OPEN_SOCKET = <<~JS
    window.cableProbe = (send) => new Promise((resolve) => {
      const events = []
      const socket = new WebSocket(`ws://${location.host}/cable`, ["actioncable-v1-json", "actioncable-unsupported"])
      socket.onmessage = (event) => {
        const message = JSON.parse(event.data)
        if (message.type === "ping") return
        events.push(message)
        if (message.type === "welcome") send(socket)
      }
      socket.onclose = (event) => resolve({ events, code: event.code })
      setTimeout(() => { socket.close(); resolve({ events, code: "open" }) }, 3000)
    })
  JS

  setup do
    sign_in_as(create_veteran(name: "Mallory", email: "mallory@example.com", username: "mallory"))
    visit overview_path
    page.execute_script(OPEN_SOCKET)
  end

  test "a socket sending commands faster than any page would is closed for good" do
    result = probe(<<~JS)
      for (let i = 0; i < 200; i++) {
        socket.send(JSON.stringify({ command: "subscribe", identifier: JSON.stringify({ channel: "MapWeatherChannel", n: i }) }))
      }
    JS
    save_result("cable_limits_flood", result)

    disconnect = result["events"].find { |e| e["type"] == "disconnect" }
    assert_equal({ "type" => "disconnect", "reason" => "too_many_messages", "reconnect" => false }, disconnect)
    assert_operator result["events"].count { |e| e["type"] == "confirm_subscription" }, :<, 200
  end

  test "a frame far larger than any command is refused" do
    result = probe('socket.send("x".repeat(200000))')
    save_result("cable_limits_frame", result)

    assert_equal 1009, result["code"]
  end

  test "one member's sockets past the cap are closed" do
    mallory = User.find_by!(username: "mallory")
    assert eventually { ActionCable.server.connections.count { |c| c.current_user == mallory } == 1 },
           "the map page opens its own socket first"

    results = using_wait_time(10) do
      page.evaluate_async_script(<<~JS)
        Promise.all(Array.from({ length: 9 }, () => cableProbe(() => {}))).then(arguments[0])
      JS
    end
    save_result("cable_limits_sockets", results)

    turned_away = results.count { |r| r["events"].include?("type" => "disconnect", "reason" => "too_many_connections", "reconnect" => true) }
    assert_equal 9 - (ApplicationCable::Connection::SOCKETS_PER_USER - 1), turned_away
  end

  test "one socket can't hold more than a handful of subscriptions" do
    result = probe(<<~JS)
      for (let i = 0; i < 20; i++) {
        socket.send(JSON.stringify({ command: "subscribe", identifier: JSON.stringify({ channel: "MapWeatherChannel", n: i }) }))
      }
    JS
    save_result("cable_limits_subscriptions", result)

    types = result["events"].map { |e| e["type"] }
    assert_equal ApplicationCable::Channel::SUBSCRIPTIONS_PER_SOCKET, types.count("confirm_subscription")
    assert_equal 20 - ApplicationCable::Channel::SUBSCRIPTIONS_PER_SOCKET, types.count("reject_subscription")
  end

  test "an ordinary page's traffic is untouched" do
    result = probe(<<~JS)
      socket.send(JSON.stringify({ command: "subscribe", identifier: JSON.stringify({ channel: "MapWeatherChannel" }) }))
    JS

    assert_equal "open", result["code"]
    assert result["events"].any? { |e| e["type"] == "confirm_subscription" }
  end

  private

  def probe(send_js)
    using_wait_time(10) do
      page.evaluate_async_script("cableProbe((socket) => { #{send_js} }).then(arguments[0])")
    end
  end

  def save_result(name, result)
    path = Rails.root.join("tmp/screenshots/#{name}.json")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, JSON.pretty_generate(result))
  end
end
