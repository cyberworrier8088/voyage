# frozen_string_literal: true

module MapParty
  TONES = %w[gold sky grape pink green red].freeze
  EMOTES = [
    { name: "yay", url: "/emotes/yay.gif" },
    { name: "tw_sparkling_heart", url: "/emotes/tw_sparkling_heart.png" },
    { name: "heavysob", url: "/emotes/heavysob.png" },
    { name: "upvote", url: "/emotes/upvote.png" },
    { name: "peefest", url: "/emotes/peefest.png" }
  ].freeze
  CACHET = "https://cachet.dunkirk.sh/emojis/"

  def self.tone_for(user) = TONES[user.id % TONES.size]

  # Keyed to the user so every tab and subscription shares one cursor, and keyed with the app
  # secret so the id can't be traced back to a user id.
  def self.cursor_id(user)
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "map-cursor:#{user.id}").first(16)
  end

  def self.emotes = EMOTES

  # Pulls each emoji's current image from cachet into public/emotes; run by hand when one is re-uploaded.
  def self.fetch!(dir: Rails.root.join("public/emotes"))
    client = Faraday.new(headers: { "User-Agent" => "Mozilla/5.0 (voyage)" }) do |f|
      f.options.timeout = 15
      f.options.open_timeout = 5
    end
    EMOTES.map do |emote|
      meta = client.get("#{CACHET}#{emote[:name]}")
      raise "cachet answered #{meta.status} for #{emote[:name]}" unless meta.status == 200

      image_url = JSON.parse(meta.body).fetch("imageUrl")
      raise "unexpected image host for #{emote[:name]}: #{image_url}" unless image_url.start_with?("https://emoji.slack-edge.com/")

      image = client.get(image_url)
      raise "image fetch answered #{image.status} for #{emote[:name]}" unless image.status == 200

      path = dir.join(File.basename(emote[:url]))
      File.binwrite(path, image.body)
      path
    end
  end
end
