# frozen_string_literal: true

require "vips"

# Every layer file is a full 1500x1500 canvas with the part already in place, so composing is a plain stack.
# Each file is one flat colour on transparency; only its alpha is used, and the colour comes from the parts.
module Avatar
  ROOT = Rails.root.join("app/assets/images/avatar")
  CANVAS = 1500
  SIZE = 512
  # Browser copies under ROOT/web, made by `bin/rails avatar:web`; composing reads the full-size PNGs.
  WEB_SIZE = 1024
  NONE = "none"

  # Bottom to top.
  LAYERS = %w[background left_arm right_arm base left_hand right_hand left_eye right_eye mouth neckwear headwear].freeze
  OPTIONAL = %w[left_arm right_arm left_hand right_hand neckwear headwear].freeze
  # These layers take any number of items, stored as a list; the rest take one item.
  MULTI = %w[headwear neckwear].freeze
  # Parts that can be mirrored to the other side of the head.
  FLIPPABLE = %w[headwear].freeze
  CHOSEN = (LAYERS - %w[base]).freeze
  LABELS = { "background" => "Background", "left_eye" => "Left eye", "right_eye" => "Right eye",
             "mouth" => "Mouth", "left_arm" => "Left arm", "right_arm" => "Right arm",
             "left_hand" => "Left hand", "right_hand" => "Right hand", "neckwear" => "Neckwear",
             "headwear" => "Headwear" }.freeze

  GROUPS = { "background" => %w[background], "body" => %w[base], "arms" => %w[left_arm right_arm],
             "hands" => %w[left_hand right_hand], "face" => %w[left_eye right_eye mouth],
             "neckwear" => %w[neckwear], "headwear" => %w[headwear] }.freeze
  GROUP_LABELS = { "background" => "Background", "body" => "Body", "arms" => "Arms", "hands" => "Hands",
                   "face" => "Face", "neckwear" => "Neckwear", "headwear" => "Headwear" }.freeze
  GROUP_OF = GROUPS.flat_map { |group, layers| layers.map { |layer| [ layer, group ] } }.to_h.freeze

  # White in these layers takes the group colour; black takes the ink colour. Neckwear has no ink of its own, so its black
  # is a darker shade of its colour.
  TWO_TONE = %w[left_eye right_eye mouth left_arm right_arm left_hand right_hand neckwear].freeze
  INK_KEYS = { "face" => "face_ink", "arms" => "arms_ink", "hands" => "hands_ink" }.freeze
  INK_LABELS = { "face_ink" => "Face line", "arms_ink" => "Arm line", "hands_ink" => "Hand line" }.freeze
  SHADE = 0.55

  # The hand artwork sits where only the raised arm reaches, so a hand without that arm floats.
  RAISED_ARM = "4"
  HAND_OF = { "left_arm" => "left_hand", "right_arm" => "right_hand" }.freeze

  # One picker panel per tab; paired layers share a tab so the two sides sit next to each other.
  # The body tab only picks a colour, since the base has a single shape.
  TABS = { "background" => %w[background], "body" => %w[base], "eyes" => %w[left_eye right_eye],
           "mouth" => %w[mouth], "arms" => %w[left_arm right_arm], "hands" => %w[left_hand right_hand],
           "neckwear" => %w[neckwear], "headwear" => %w[headwear] }.freeze
  TAB_LABELS = { "background" => "Background", "body" => "Body", "eyes" => "Eyes", "mouth" => "Mouth",
                 "arms" => "Arms", "hands" => "Hands", "neckwear" => "Neckwear", "headwear" => "Headwear" }.freeze

  PALETTE = { "6ee3e5" => "Pearl Aqua", "f6e67e" => "Light Gold", "e65160" => "Lobster Pink",
              "9f3880" => "Raspberry Plum", "2494cc" => "Blue Bell", "6fbe55" => "Moss Green",
              "e7cd65" => "Straw Gold" }.freeze
  # Any six digit hex colour is kept; PALETTE only supplies the colours that random avatars are dealt.
  HEX = /\A\h{6}\z/
  DARK = "231339"
  DARK_NAME = "Dark Amethyst"
  # The page background (--color-ground-200), so the saved png never shows white or transparent corners.
  PAPER = "f3eedb"
  BACKDROP = "backdrop_color"
  BACKDROP_LABEL = "Backdrop"

  # Prize-only parts: pickable only with an Unlock row keyed "<layer>/<name>".
  LOCKED = { "headwear" => %w[9 17 23 26 27 28], "neckwear" => %w[4 10 12 13 14 15] }.freeze
  ALL_UNLOCKED = LOCKED.flat_map { |layer, names| names.map { |name| "#{layer}/#{name}" } }.freeze

  DEFAULT = { "background" => "circle", "left_eye" => "6", "right_eye" => "6", "mouth" => "2",
              "left_arm" => "1", "right_arm" => "1", "left_hand" => NONE, "right_hand" => NONE,
              "neckwear" => [], "headwear" => [],
              "background_color" => "f6e67e", "body_color" => "2494cc", "arms_color" => "2494cc",
              "hands_color" => "6ee3e5",
              "face_color" => DARK, "neckwear_color" => "e65160", "headwear_color" => "9f3880",
              "face_ink" => DARK, "arms_ink" => DARK, "hands_ink" => DARK, BACKDROP => PAPER,
              "headwear_flip" => "0" }.freeze

  # Strong parameters for a form that posts avatar parts: list layers take an array of items, or a single item.
  def self.permitted_keys = DEFAULT.keys + MULTI.map { |key| { key => [] } }

  def self.options(layer)
    @options ||= {}
    @options[layer] ||= Dir.children(ROOT.join(layer)).filter_map { |file| File.basename(file, ".png") }
                          .sort_by { |name| [ name.to_i, name ] }.freeze
  end

  NAMES = {
    "headwear" => { "1" => "Face mask", "2" => "Beanie", "3" => "Bucket hat", "4" => "Helmet", "5" => "Sailboat",
                    "6" => "Round glasses", "7" => "Star glasses", "8" => "Wide glasses", "9" => "Square glasses",
                    "10" => "Earflap hat", "11" => "Propeller cap", "12" => "Goggles", "13" => "Baseball cap",
                    "14" => "Headset", "15" => "Crocodile cap", "16" => "Flower", "17" => "Banana peel",
                    "18" => "Fish", "19" => "Apple", "20" => "Graduation cap", "21" => "Stethoscope",
                    "22" => "Eye patch", "23" => "Boater hat", "24" => "Face shield", "25" => "Party hat",
                    "26" => "Fez", "27" => "Fish hat", "28" => "Skull mask" },
    "neckwear" => { "1" => "Ribbon bow", "2" => "Bandana", "3" => "Cowl scarf", "4" => "Collar", "5" => "Necktie",
                    "6" => "Pendant necklace", "7" => "Earmuffs", "8" => "Neckerchief", "9" => "Shawl",
                    "10" => "Long scarf", "11" => "Knotted scarf", "12" => "Ribbon bowtie",
                    "13" => "Compass necklace", "14" => "Voyager's pendant", "15" => "Worn-down scarf" }
  }.freeze

  def self.label(layer, name) = NAMES.dig(layer, name) || "#{LABELS.fetch(layer)} #{name}"

  def self.locked?(layer, name) = LOCKED.fetch(layer, []).include?(name) && options(layer).include?(name)

  def self.allowed?(layer, name, unlocked) = !locked?(layer, name) || unlocked.include?("#{layer}/#{name}")

  # Random avatars keep these groups off the body colour; arms may match it, like the default.
  # The background also avoids every other part colour unless the palette runs out.
  OFF_BODY = %w[background face hands neckwear headwear].freeze
  # Closer than this in RGB counts as the same colour, so Light Gold and Straw Gold never sit on each other.
  SIMILAR_DISTANCE = 60

  def self.similar?(hex, other)
    hex.scan(/../).zip(other.scan(/../)).sum { |a, b| (a.hex - b.hex)**2 } < SIMILAR_DISTANCE**2
  end

  def self.colors(group)
    group == "face" ? PALETTE.merge(DARK => DARK_NAME) : PALETTE
  end

  def self.optional?(layer) = OPTIONAL.include?(layer)

  def self.color_key(group) = "#{group}_color"

  def self.path(layer, name) = "avatar/web/#{layer}/#{name}.webp"

  def self.thumb_path(layer, name) = "avatar/thumbs/#{layer}-#{name}.png"

  # Parts drawn in more than one colour keep everything but the tintable area in a second file.
  def self.fixed?(layer, name)
    @fixed ||= Hash.new { |cache, key| cache[key] = ROOT.join("#{key[0]}_fixed", "#{key[1]}.png").exist? }
    @fixed[[ layer, name ]]
  end

  def self.fixed_path(layer, name) = "avatar/web/#{layer}_fixed/#{name}.webp"

  def self.fixed_thumb_path(layer, name) = "avatar/thumbs/#{layer}-#{name}-fixed.png"

  def self.flip_key(layer) = "#{layer}_flip"

  # Judged on the thumb, which is the part cropped to its own bounds, so a flipped copy lines up with it.
  def self.symmetric?(layer, name)
    @symmetric ||= Hash.new do |cache, key|
      files = [ ROOT.join("thumbs", "#{key[0]}-#{key[1]}.png") ]
      files << ROOT.join("thumbs", "#{key[0]}-#{key[1]}-fixed.png") if fixed?(*key)
      cache[key] = files.all? do |file|
        image = Vips::Image.new_from_file(file.to_s)
        (image - image.fliphor).abs.max < 24
      end
    end
    @symmetric[[ layer, name ]]
  end

  # Unknown keys are dropped and unknown or locked values fall back to the default, so a stale form never breaks a save.
  # A list layer keeps the valid items it was given, in catalogue order.
  def self.normalize(parts, unlocked: [])
    parts = (parts || {}).to_h.stringify_keys
    shapes = CHOSEN.index_with do |layer|
      if MULTI.include?(layer)
        given = Array(parts[layer]).map(&:to_s)
        next options(layer).select { |name| given.include?(name) && allowed?(layer, name, unlocked) }
      end

      value = parts[layer].to_s
      next value if options(layer).include?(value) && allowed?(layer, value, unlocked)
      next NONE if optional?(layer) && value == NONE

      DEFAULT.fetch(layer)
    end
    HAND_OF.each { |arm, hand| shapes[hand] = NONE unless shapes[arm] == RAISED_ARM }
    colors = (GROUPS.keys.map { |group| color_key(group) } + INK_KEYS.values + [ BACKDROP ]).to_h do |key|
      value = parts[key].to_s.downcase
      [ key, value.match?(HEX) ? value : DEFAULT.fetch(key) ]
    end
    flips = FLIPPABLE.to_h { |layer| [ flip_key(layer), parts[flip_key(layer)].to_s == "1" ? "1" : "0" ] }
    shapes.merge(colors, flips)
  end

  def self.color_of(parts, layer) = parts.fetch(color_key(GROUP_OF.fetch(layer)))

  def self.chosen(parts, layer) = Array(parts[layer]) - [ NONE ]

  def self.ink_group(layer) = layer == "neckwear" ? "neckwear_shade" : INK_KEYS.fetch(GROUP_OF.fetch(layer))

  def self.ink_of(parts, layer)
    group = ink_group(layer)
    group == "neckwear_shade" ? shade(color_of(parts, "neckwear")) : parts.fetch(group)
  end

  def self.shade(hex) = hex.scan(/../).map { |channel| format("%02x", (channel.hex * SHADE).round) }.join

  def self.random
    parts = CHOSEN.to_h do |layer|
      free = options(layer).reject { |name| locked?(layer, name) }
      next [ layer, free.sample(rand(0..2)) ] if MULTI.include?(layer)

      [ layer, (free + (optional?(layer) ? [ NONE ] : [])).sample ]
    end
    body = parts[color_key("body")] = colors("body").keys.sample
    pick = lambda do |group, avoid|
      allowed = ->(others) { colors(group).keys.reject { |hex| others.any? { |other| similar?(hex, other) } } }
      (allowed.(avoid).presence || allowed.([ body ])).sample
    end
    (GROUPS.keys - [ "body", "background" ]).each do |group|
      parts[color_key(group)] = pick.(group, OFF_BODY.include?(group) ? [ body ] : [])
    end
    parts[color_key("background")] = pick.("background", (GROUPS.keys - [ "background" ]).map { |group| parts[color_key(group)] })
    INK_KEYS.each { |group, key| parts[key] = pick.("face", [ parts[color_key(group)], body ]) }
    FLIPPABLE.each { |layer| parts[flip_key(layer)] = [ "0", "1" ].sample }
    normalize(parts)
  end

  # Downloads carry the spiral and wordmark in opposite corners; the Slack photo gets SLACK_OVERLAY instead.
  # Measured on the 1500px source canvas.
  BRAND_MARGIN = 48
  SPIRAL_WIDTH = 240
  WORDMARK_WIDTH = 520
  SLACK_OVERLAY = Rails.root.join("app/assets/images/slack_photo_overlay.png")

  # Decoding every CANVAS-sized layer for each compose took several hundred MB and got the web pod OOM-killed, so each
  # file is shrunk to SIZE once and kept as png bytes (about 1MB for every file).
  SHRUNK = Concurrent::Map.new

  def self.compose(parts, branded: false, slack: false)
    parts = normalize(parts, unlocked: ALL_UNLOCKED)
    layers = LAYERS.flat_map do |layer|
      names = if layer == "base" then [ "body" ]
              elsif MULTI.include?(layer) then parts[layer]
              else [ parts[layer] ]
              end
      names.flat_map { |name| name == NONE ? [] : layer_stack(parts, layer, name) }
    end
    paper = Vips::Image.black(SIZE, SIZE).new_from_image(parts.fetch(BACKDROP).scan(/../).map(&:hex)).copy(interpretation: :srgb)
    image = paper.composite(layers, Array.new(layers.size, :over))
    image = if slack then image.composite2(shrunk_layer(SLACK_OVERLAY), :over)
            elsif branded then brand(image)
            else image
            end
    image.cast(:uchar).write_to_buffer(".png")
  ensure
    # Ruby can't see libvips memory, so without this the finished images pile up between requests until the pod OOMs.
    GC.start
  end

  def self.shrunk_layer(path)
    png = SHRUNK.compute_if_absent(path.to_s) do
      Vips::Image.thumbnail(path.to_s, SIZE, height: SIZE, size: :force).write_to_buffer(".png")
    end
    Vips::Image.new_from_buffer(png, "")
  end

  def self.layer_stack(parts, layer, name)
    flipped = FLIPPABLE.include?(layer) && parts[flip_key(layer)] == "1"
    source = shrunk_layer(ROOT.join(layer, "#{name}.png"))
    source = source.fliphor if flipped
    stack = if TWO_TONE.include?(layer)
              white = source[0].cast(:float) / 255
              [ tint((source[3] * white.linear(-1, 1)).cast(:uchar), ink_of(parts, layer)),
                tint((source[3] * white).cast(:uchar), color_of(parts, layer)) ]
            else
              [ tint(source[3], color_of(parts, layer)) ]
            end
    if fixed?(layer, name)
      fixed = shrunk_layer(ROOT.join("#{layer}_fixed", "#{name}.png"))
      stack << (flipped ? fixed.fliphor : fixed)
    end
    stack
  end

  def self.brand(image)
    scale = SIZE.fdiv(CANVAS)
    margin = (BRAND_MARGIN * scale).round
    spiral = Vips::Image.thumbnail(Rails.public_path.join("icon.png").to_s, (SPIRAL_WIDTH * scale).round)
    wordmark = Vips::Image.thumbnail(Rails.public_path.join("logo.webp").to_s, (WORDMARK_WIDTH * scale).round)
    image.composite2(spiral, :over, x: margin, y: margin)
         .composite2(wordmark, :over, x: SIZE - wordmark.width - margin, y: SIZE - wordmark.height - margin)
  end

  def self.tint(alpha, hex)
    alpha.new_from_image(hex.scan(/../).map(&:hex)).bandjoin(alpha).copy(interpretation: :srgb)
  end

  private_class_method :tint, :brand, :layer_stack, :shrunk_layer
end
