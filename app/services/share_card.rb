# frozen_string_literal: true

require "open3"
require "tempfile"

# Uses ImageMagick, not a headless browser: one binary, one process, no
# network. Fonts are vendored as TTFs in vendor/fonts since no rasteriser
# reads the woff2 files in app/assets/fonts.
#
# Nothing on the card identifies the person — it's pasted into far less
# private places than the page it advertises.
class ShareCard
  Error = Class.new(StandardError)

  WIDTH = 1200
  HEIGHT = 630

  FONT_DIR = Rails.root.join("vendor/fonts")
  BODY = FONT_DIR.join("NationalPark-Regular.ttf").to_s
  HEAVY = FONT_DIR.join("NationalPark-Bold.ttf").to_s
  GLYPHS = FONT_DIR.join("BadgeGlyphs.ttf").to_s

  HERO = Rails.root.join("app/assets/images/landing/hero.webp").to_s
  LOGO = Rails.root.join("public", Keep::LOGO_URL.delete_prefix("/")).to_s

  # Bump on any drawing change to invalidate every stored card (part of the digest).
  VERSION = 11

  def self.binary = ENV.fetch("MAGICK_BIN", "magick")

  # Runs synchronously on a public endpoint on cache miss — must not hang.
  RENDER_TIMEOUT = 15

  # Locked-down ImageMagick policy (config/imagemagick/policy.xml): no
  # delegates, raster coders only, resource ceilings.
  MAGICK_ENV = { "MAGICK_CONFIGURE_PATH" => Rails.root.join("config/imagemagick").to_s }.freeze

  def self.digest_for(user)
    Digest::SHA256.hexdigest([
      VERSION, user.username, user.card_color, user.sigil,
      user.portrait, user.avatar_url, user.avatar.attached? && user.avatar.blob&.checksum, user.level,
      user.counted_hours.round, user.projects.real.approved.count,
      user.badges.pinned.pluck(:key),
      card_stickers_for(user).pluck(:kind, :x, :y, :rotation, "users.card_color")
    ].join("\0"))[0, 16]
  end

  def initialize(user)
    @user = user
  end

  def to_png
    render
  rescue Error
    # Retry once without the avatar: a stored image ImageMagick can't decode
    # should produce a silhouette card, not no card at all.
    raise unless @avatar_drawn

    Rails.logger.warn("[share-card] redrawing user #{user.id} without their avatar")
    @avatar_drawn = false
    @silhouette_only = true
    render
  end

  private

  attr_reader :user

  def render
    out, err, status = run_command(*command)
    raise Error, "#{self.class.binary} failed: #{err.truncate(500)}" unless status.success?
    raise Error, "#{self.class.binary} produced nothing" if out.empty?

    out
  rescue Errno::ENOENT, Errno::EACCES => e
    raise Error, "#{self.class.binary} is not runnable: #{e.message}"
  ensure
    tempfiles.each { |file| file.close! }
    @tempfiles = nil
    @portrait_path = nil
  end

  # capture3 would wait forever; this adds a deadline. Reads run in their own
  # threads so a killed process's closed pipes don't hang the read.
  def run_command(*cmd)
    Open3.popen3(MAGICK_ENV, *cmd) do |stdin, stdout, stderr, waiter|
      stdin.close
      stdout.binmode
      stderr.binmode
      out = Thread.new { stdout.read }
      err = Thread.new { stderr.read }

      unless waiter.join(RENDER_TIMEOUT)
        Process.kill("KILL", waiter.pid)
        waiter.join
        raise Error, "#{self.class.binary} did not finish within #{RENDER_TIMEOUT}s"
      end

      [ out.value, err.value, waiter.value ]
    end
  end

  def command
    [ self.class.binary ] + ground + logo + panel + stickers + portrait + headline + summary + display + footer + [ "png:-" ]
  end

  STICKER = 46
  # Rotation grows the bounding box; every sticker is padded to this square so its centre stays put.
  STICKER_BOX = (STICKER * Math.sqrt(2)).ceil
  STICKER_LIMIT = 40
  # The blank stretch of the colour panel between the summary (or achievements) and the footer.
  STICKER_FIELD_X = 72
  STICKER_FIELD_W = 640

  # Newest first so the limit keeps the most recently touched stickers.
  def self.card_stickers_for(user)
    user.guestbook_stickers.with_art.by_placers_in_good_standing.reorder(updated_at: :desc, id: :desc).limit(STICKER_LIMIT)
  end

  def card_stickers = self.class.card_stickers_for(user)

  # Avatar stickers become a disc in the placer's card colour: no faces, and no network fetch while drawing.
  def stickers
    top = (pinned.any? ? summary_y + 90 + CHIP : summary_y + 40) + STICKER / 2
    height = FOOTER_Y - 12 - STICKER / 2 - top
    card_stickers.includes(:placer).to_a.reverse.flat_map do |sticker|
      x = STICKER_FIELD_X + STICKER / 2 + (sticker.x.to_f * (STICKER_FIELD_W - STICKER)).round - STICKER_BOX / 2
      y = top + (sticker.y.to_f * height).round - STICKER_BOX / 2
      art = sticker.kind == Stickers::AVATAR ? disc(sticker.placer) : cutout(sticker.entry)
      next [] if art.nil?

      [ "(" ] + art + [ "-background", "none", "-gravity", "Center", "-extent", "#{STICKER_BOX}x#{STICKER_BOX}",
        "-rotate", sticker.rotation.to_s, "-extent", "#{STICKER_BOX}x#{STICKER_BOX}", ")",
        "-gravity", "NorthWest", "-compose", "over", "-geometry", format("%+d%+d", x, y), "-composite" ]
    end
  end

  def disc(placer)
    r = STICKER / 2
    [ "-size", "#{STICKER}x#{STICKER}", "xc:none", "-fill", colour(FILLS.fetch(placer.card_color, FILLS["sky"])),
      "-stroke", colour("paper-50"), "-strokewidth", "3", "-draw", "circle #{r},#{r} #{r},2" ]
  end

  def cutout(entry)
    return nil unless entry.file.exist?

    [ "#{entry.file}[0]", "-background", "none", "-resize", "#{STICKER}x#{STICKER}" ]
  end

  def ground
    [ HERO, "-resize", "#{WIDTH}x#{HEIGHT}^", "-gravity", "Center", "-extent", "#{WIDTH}x#{HEIGHT}",
      "(", "-size", "#{WIDTH}x#{HEIGHT}", "gradient:none-#{colour('ink-900')}",
      "-channel", "A", "-evaluate", "Multiply", "0.5", "+channel", ")",
      "-compose", "over", "-composite" ]
  end

  LOGO_WIDTH = 320
  LOGO_X = WIDTH - LOGO_WIDTH - 48
  LOGO_Y = 44
  SHADE_PAD = 100

  # A blurred dark ellipse behind the logo keeps it legible over the sky.
  def logo
    shade_w = LOGO_WIDTH + SHADE_PAD * 2
    shade_h = LOGO_WIDTH / 3 + SHADE_PAD * 2
    [ "(", "-size", "#{shade_w}x#{shade_h}", "xc:none", "-fill", colour("ink-900"),
      "-draw", "ellipse #{shade_w / 2},#{shade_h / 2} #{LOGO_WIDTH / 2 + 30},#{LOGO_WIDTH / 6 + 30} 0,360",
      "-blur", "0x40", "-channel", "A", "-evaluate", "Multiply", "0.55", "+channel", ")",
      "-gravity", "NorthWest", "-compose", "over", "-geometry", "+#{LOGO_X - SHADE_PAD}+#{LOGO_Y - SHADE_PAD + 10}", "-composite",
      "(", LOGO, "-background", "none", "-resize", "#{LOGO_WIDTH}x", ")",
      "-gravity", "NorthWest", "-compose", "over", "-geometry", "+#{LOGO_X}+#{LOGO_Y}", "-composite" ]
  end

  # Mirrors .profile-card--<key> in application.css: fill, then whether the
  # text on it is dark or light.
  FILLS = {
    "sky" => "sky-500", "gold" => "gold-300", "straw" => "gold-500", "eggshell" => "paper-100",
    "green" => "green-500", "pink" => "pink-500", "grape" => "grape-500", "blue" => "blue-500", "ink" => "ink-900"
  }.freeze
  DEEPENED = %w[pink blue].freeze
  LIGHT_INK = %w[pink grape blue ink].freeze
  # --plate-fill keeps 55% of the chroma in oklch.
  CHROMA = 0.55

  FADE_FROM = 440
  FADE_TO = 1040

  SIGIL_W = 460
  SIGIL_H = SIGIL_W * 250 / 350

  # The card colour covers the left side and fades out across the art.
  def panel
    [ "(", "-size", "#{WIDTH}x#{HEIGHT}", "-define", "gradient:vector=#{FADE_FROM},0,#{FADE_TO},0",
      "gradient:#{fill_colour}-none", "-channel", "A", "-sigmoidal-contrast", "4,50%", "+channel", ")",
      "-compose", "over", "-composite",
      "(", sigil_path, "-resize", "#{SIGIL_W}x#{SIGIL_H}!", "-fill", ink, "-colorize", "100",
      "-channel", "A", "-evaluate", "Multiply", "0.1", "+channel", ")",
      "-gravity", "NorthWest", "-geometry", "+#{PORTRAIT_X + 180}+#{HEIGHT - SIGIL_H + 30}", "-compose", "over", "-composite" ]
  end

  def fill_colour
    hex = colour(FILLS.fetch(user.card_color, FILLS["sky"]))
    hex = mix(hex, colour("ink-900"), 0.2) if DEEPENED.include?(user.card_color)
    desaturate(hex, CHROMA)
  end

  # sRGB -> OKLab, scale a and b (chroma), back: the same maths as
  # oklch(from <colour> l calc(c * 0.55) h) in CSS.
  def desaturate(hex, factor)
    r, g, b = hex.delete("#").scan(/../).map { |c| to_linear(c.to_i(16) / 255.0) }
    l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    lab_l = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    lab_a = (1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s) * factor
    lab_b = (0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s) * factor
    l = (lab_l + 0.3963377774 * lab_a + 0.2158037573 * lab_b)**3
    m = (lab_l - 0.1055613458 * lab_a - 0.0638541728 * lab_b)**3
    s = (lab_l - 0.0894841775 * lab_a - 1.2914855480 * lab_b)**3
    rgb = [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    ]
    format("#%02x%02x%02x", *rgb.map { |c| (from_linear(c).clamp(0, 1) * 255).round })
  end

  def to_linear(c) = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4

  def from_linear(c) = c <= 0.0031308 ? c * 12.92 : 1.055 * (c**(1 / 2.4)) - 0.055

  def light_ink? = LIGHT_INK.include?(user.card_color)

  def ink = light_ink? ? colour("paper-50") : colour("ink-900")

  def ink_muted = light_ink? ? colour("paper-100") : colour("ink-700")

  def mix(a, b, weight)
    pair = [ a, b ].map { |hex| hex.delete("#").scan(/../).map { |c| c.to_i(16) } }
    format("#%02x%02x%02x", *pair.transpose.map { |x, y| (x * (1 - weight) + y * weight).round })
  end

  def sigil_path
    name = User::SIGILS.include?(user.sigil) ? user.sigil : User::SIGILS.first
    Rails.root.join("app/assets/images/landing/#{name}.png").to_s
  end

  PORTRAIT_SIZE = 150
  PORTRAIT_X = 72
  PORTRAIT_Y = 110

  # Always a local path, never a URL — ImageMagick would fetch a URL itself,
  # making this renderer capable of outbound requests. FetchAvatarJob is the
  # only thing that touches the network, and it has a host allowlist.
  def portrait
    file = portrait_path

    [ "-gravity", "NorthWest", "(", file, "-background", "none", "-resize", "#{PORTRAIT_SIZE}x#{PORTRAIT_SIZE}!",
      "-alpha", "set",
      "(", "-size", "#{PORTRAIT_SIZE}x#{PORTRAIT_SIZE}", "xc:none", "-fill", "white",
      "-draw", "circle #{half},#{half} #{half},0", ")",
      "-compose", "copyopacity", "-composite", ")",
      "-compose", "over", "-geometry", "+#{PORTRAIT_X}+#{PORTRAIT_Y}", "-composite" ] +
      stroke(colour("ink-900"), 4) +
      draw("circle #{PORTRAIT_X + half},#{PORTRAIT_Y + half} " \
           "#{PORTRAIT_X + half},#{PORTRAIT_Y}")
  end

  def portrait_path
    return public_portrait if @silhouette_only || !user.avatar.attached?

    @portrait_path ||= begin
      # Extension matches content type, since ImageMagick decodes by extension.
      file = Tempfile.new([ "avatar", extension ], binmode: true)
      tempfiles << file
      file.write(user.avatar.download)
      file.flush
      @avatar_drawn = true
      file.path
    end
  rescue StandardError => e
    Rails.logger.warn("[share-card] avatar unreadable for user #{user.id}: #{e.message}")
    public_portrait
  end

  EXTENSIONS = { "image/jpeg" => ".jpg", "image/gif" => ".gif",
                 "image/webp" => ".webp", "image/png" => ".png" }.freeze

  def extension = EXTENSIONS.fetch(user.avatar.content_type, ".png")

  # Rasterized twin of the shipped SVG — the policy allows no SVG coder.
  def public_portrait
    Rails.public_path.join(
      Onboarding.portrait_url(user.portrait.presence || Onboarding::PORTRAITS.first)
        .delete_prefix("/")
        .sub(/\.svg\z/, ".png")
    ).to_s
  end

  def tempfiles = @tempfiles ||= []

  def half = PORTRAIT_SIZE / 2

  TEXT_X = PORTRAIT_X + PORTRAIT_SIZE + 32
  TEXT_W = 740 - TEXT_X
  NAME_Y = PORTRAIT_Y + 10

  def headline
    name_box + text(HEAVY, 30, ink, TEXT_X, NAME_Y + name_size + 16, "Level #{user.level}")
  end

  # Drawn into its own box so a wide name is cut where the colour starts to
  # fade rather than running over the art.
  def name_box
    [ "(", "-size", "#{TEXT_W}x#{name_size + 16}", "xc:none" ] +
      text(HEAVY, name_size, ink, 0, 0, name) +
      [ ")", "-gravity", "NorthWest", "-compose", "over", "-geometry", "+#{TEXT_X}+#{NAME_Y}", "-composite" ]
  end

  def name
    @name ||= clean(user.username).presence ? "@#{fit(clean(user.username), 21)}" : fit(Keep::NAME, 22)
  end

  def name_size
    case name.length
    when 0..11 then 64
    when 12..15 then 48
    else 38
    end
  end

  def summary_y = NAME_Y + name_size + 66

  # Derived, not stored, so the card can't disagree with the ledger.
  def summary
    shipped = user.projects.real.approved.count
    hours = user.counted_hours.round
    text(BODY, 26, ink, TEXT_X, summary_y,
         "#{pluralize(shipped, 'project')} shipped, #{pluralize(hours, 'hour')} logged.")
  end

  CHIP = 60
  CHIP_GAP = 14

  # Pinned badges as the same round gold chips the profile card shows.
  def pinned = @pinned ||= user.badges.pinned.to_a

  def display
    return [] if pinned.empty?

    text(HEAVY, 24, ink_muted, TEXT_X, summary_y + 52, "Achievements") +
      pinned.each_with_index.flat_map do |badge, i|
        chip(TEXT_X + i * (CHIP + CHIP_GAP), summary_y + 90, badge.glyph)
      end
  end

  def chip(x, y, glyph)
    r = CHIP / 2
    [ "(", "-size", "#{CHIP}x#{CHIP}", "xc:none", "-fill", colour("gold-100"),
      "-stroke", colour("ink-900"), "-strokewidth", "2", "-draw", "circle #{r},#{r} #{r},2",
      "-gravity", "Center", "-font", GLYPHS, "-pointsize", "30", "-fill", colour("ink-900"), "-stroke", "none",
      "-annotate", "+0+0", clean(glyph), ")",
      "-gravity", "NorthWest", "-compose", "over", "-geometry", "+#{x}+#{y}", "-composite" ]
  end

  def pluralize(count, noun) = "#{count} #{noun}#{'s' unless count == 1}"

  FOOTER_Y = HEIGHT - 112

  def footer
    text(HEAVY, 28, ink, PORTRAIT_X, FOOTER_Y, "Check out my profile on #{Keep::NAME}!") +
      text(BODY, 24, ink_muted, PORTRAIT_X, FOOTER_Y + 42, "#{host} · #{Keep::TAGLINE}")
  end

  def host = URI(Rails.application.config.app_url).host

  def text(font, size, colour, x, y, body, kerning: 0, gravity: "NorthWest")
    [ "-gravity", gravity, "-font", font, "-pointsize", size.to_s, "-fill", colour,
      "-stroke", "none", "-kerning", kerning.to_s, "-annotate", "+#{x}+#{y}", body ]
  end

  def stroke(colour, width) = [ "-fill", "none", "-stroke", colour, "-strokewidth", width.to_s ]

  def draw(instruction) = [ "-gravity", "NorthWest", "-draw", instruction ]

  def colour(token) = Palette[token]

  # Not shell quoting — args never touch a shell — but ImageMagick itself
  # reads a leading `@` as a filename and `%` as a format escape.
  def clean(text)
    text.to_s.gsub(/[[:cntrl:]]/, " ").delete("%").sub(/\A@+/, "").squeeze(" ").strip
  end

  def fit(text, limit)
    text.length > limit ? "#{text[0, limit - 1].strip}…" : text
  end
end
