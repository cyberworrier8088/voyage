# frozen_string_literal: true

require "test_helper"

class MapPartyTest < ActiveSupport::TestCase
  test "a fetch writes each image cachet points at, and refuses one from another host" do
    MapParty::EMOTES.each do |emote|
      host = emote[:name] == "peefest" ? "https://evil.example" : "https://emoji.slack-edge.com"
      stub_request(:get, "#{MapParty::CACHET}#{emote[:name]}")
        .to_return(status: 200, body: { imageUrl: "#{host}/T/#{emote[:name]}/x.png" }.to_json)
      stub_request(:get, "https://emoji.slack-edge.com/T/#{emote[:name]}/x.png").to_return(status: 200, body: "PNG")
    end

    Dir.mktmpdir do |dir|
      assert_raises(RuntimeError) { MapParty.fetch!(dir: Pathname(dir)) }
      assert_equal "PNG", File.read(File.join(dir, "yay.gif"))
    end
  end
end
