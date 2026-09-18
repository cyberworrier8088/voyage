# frozen_string_literal: true

require "test_helper"

class MapPartyTest < ActiveSupport::TestCase
  test "the reactions are served from this site" do
    assert_equal 5, MapParty.emotes.size
    MapParty.emotes.each do |emote|
      assert emote[:url].start_with?("/emotes/")
      assert File.exist?(Rails.root.join("public", emote[:url].delete_prefix("/"))), "#{emote[:url]} is missing"
    end
  end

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
