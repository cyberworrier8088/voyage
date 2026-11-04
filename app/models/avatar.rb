# frozen_string_literal: true

require "vips"

# Every layer file is a full 1500x1500 canvas with the part already in place, so composing is a plain stack.
# Each file is one flat colour on transparency; only its alpha is used, and the colour comes from the parts.
module Avatar
  ROOT = Rails.root.join("app/assets/images/avatar")
  CANVAS = 1500
  SIZE = 512
  NONE = "none"

  # Bottom to top.
  LAYERS = %w[background left_arm right_arm base left_hand right_hand left_eye right_eye mouth neckwear headwear].freeze
  OPTIONAL = %w[left_arm right_arm left_hand right_hand neckwear headwear].freeze
  # Outlined so a body the same colour as its background still reads.
  OUTLINED = %w[left_arm right_arm base left_hand right_hand neckwear headwear].freeze
  OUTLINE = 20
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
  DARK = "231339"
  DARK_NAME = "Dark Amethyst"
  # The page background (--color-ground-200), so the saved png never shows white or transparent corners.
  PAPER = "f3eedb"

  # Prize-only parts: pickable only with an Unlock row keyed "<layer>/<name>".
  LOCKED = { "headwear" => %w[9 17 23 26], "neckwear" => %w[4 10] }.freeze
  ALL_UNLOCKED = LOCKED.flat_map { |layer, names| names.map { |name| "#{layer}/#{name}" } }.freeze

  DEFAULT = { "background" => "circle", "left_eye" => "6", "right_eye" => "6", "mouth" => "2",
              "left_arm" => "1", "right_arm" => "1", "left_hand" => NONE, "right_hand" => NONE,
              "neckwear" => NONE, "headwear" => NONE,
              "background_color" => "f6e67e", "body_color" => "2494cc", "arms_color" => "2494cc",
              "hands_color" => "6ee3e5",
              "face_color" => DARK, "neckwear_color" => "e65160", "headwear_color" => "9f3880",
              "headwear_flip" => "0" }.freeze

  def self.options(layer)
    @options ||= {}
    @options[layer] ||= Dir.children(ROOT.join(layer)).filter_map { |file| File.basename(file, ".png") }
                          .sort_by { |name| [ name.to_i, name ] }.freeze
  end

  def self.locked?(layer, name) = LOCKED.fetch(layer, []).include?(name) && options(layer).include?(name)

  def self.allowed?(layer, name, unlocked) = !locked?(layer, name) || unlocked.include?("#{layer}/#{name}")

  def self.colors(group)
    group == "face" ? PALETTE.merge(DARK => DARK_NAME) : PALETTE
  end

  def self.optional?(layer) = OPTIONAL.include?(layer)

  def self.color_key(group) = "#{group}_color"

  def self.path(layer, name) = "avatar/#{layer}/#{name}.png"

  def self.thumb_path(layer, name) = "avatar/thumbs/#{layer}-#{name}.png"

  # Parts drawn in more than one colour keep everything but the tintable area in a second file.
  def self.fixed?(layer, name)
    @fixed ||= Hash.new { |cache, key| cache[key] = ROOT.join("#{key[0]}_fixed", "#{key[1]}.png").exist? }
    @fixed[[ layer, name ]]
  end

  def self.fixed_path(layer, name) = "avatar/#{layer}_fixed/#{name}.png"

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
  def self.normalize(parts, unlocked: [])
    parts = (parts || {}).to_h.stringify_keys
    shapes = CHOSEN.index_with do |layer|
      value = parts[layer].to_s
      next value if options(layer).include?(value) && allowed?(layer, value, unlocked)
      next NONE if optional?(layer) && value == NONE

      DEFAULT.fetch(layer)
    end
    HAND_OF.each { |arm, hand| shapes[hand] = NONE unless shapes[arm] == RAISED_ARM }
    colors = GROUPS.keys.to_h do |group|
      key = color_key(group)
      value = parts[key].to_s.downcase
      [ key, colors(group).key?(value) ? value : DEFAULT.fetch(key) ]
    end
    flips = FLIPPABLE.to_h { |layer| [ flip_key(layer), parts[flip_key(layer)].to_s == "1" ? "1" : "0" ] }
    shapes.merge(colors, flips)
  end

  def self.color_of(parts, layer) = parts.fetch(color_key(GROUP_OF.fetch(layer)))

  def self.random
    parts = CHOSEN.to_h do |layer|
      free = options(layer).reject { |name| locked?(layer, name) }
      [ layer, (free + (optional?(layer) ? [ NONE ] : [])).sample ]
    end
    GROUPS.each_key { |group| parts[color_key(group)] = colors(group).keys.sample }
    FLIPPABLE.each { |layer| parts[flip_key(layer)] = [ "0", "1" ].sample }
    normalize(parts)
  end

  # Copies that leave the site (downloads, the Slack photo) carry the spiral and wordmark in opposite corners.
  BRAND_MARGIN = 48
  SPIRAL_WIDTH = 240
  WORDMARK_WIDTH = 520

  def self.compose(parts, branded: false)
    parts = normalize(parts, unlocked: ALL_UNLOCKED)
    layers = LAYERS.flat_map do |layer|
      name = layer == "base" ? "body" : parts[layer]
      next [] if name == NONE

      flipped = FLIPPABLE.include?(layer) && parts[flip_key(layer)] == "1"
      alpha = Vips::Image.new_from_file(ROOT.join(layer, "#{name}.png").to_s)[3]
      alpha = alpha.fliphor if flipped
      stack = [ tint(alpha, color_of(parts, layer)) ]
      if fixed?(layer, name)
        fixed = Vips::Image.new_from_file(ROOT.join("#{layer}_fixed", "#{name}.png").to_s)
        fixed = fixed.fliphor if flipped
        stack << fixed
        alpha = alpha.maxpair(fixed[3])
      end
      stack.unshift(tint(outline(alpha), DARK)) if OUTLINED.include?(layer)
      stack
    end
    paper = Vips::Image.black(CANVAS, CANVAS).new_from_image(PAPER.scan(/../).map(&:hex)).copy(interpretation: :srgb)
    image = layers.reduce(paper) { |stack, layer| stack.composite2(layer, :over) }
    image = brand(image) if branded
    image.resize(SIZE.fdiv(CANVAS)).write_to_buffer(".png")
  end

  def self.brand(image)
    spiral = Vips::Image.new_from_file(Rails.public_path.join("icon.png").to_s)
    spiral = spiral.resize(SPIRAL_WIDTH.fdiv(spiral.width))
    wordmark = Vips::Image.new_from_file(Rails.public_path.join("logo.webp").to_s)
    wordmark = wordmark.resize(WORDMARK_WIDTH.fdiv(wordmark.width))
    image.composite2(spiral, :over, x: BRAND_MARGIN, y: BRAND_MARGIN)
         .composite2(wordmark, :over, x: CANVAS - wordmark.width - BRAND_MARGIN, y: CANVAS - wordmark.height - BRAND_MARGIN)
  end

  def self.tint(alpha, hex)
    alpha.new_from_image(hex.scan(/../).map(&:hex)).bandjoin(alpha).copy(interpretation: :srgb)
  end

  # Grows the shape by OUTLINE pixels in every direction with a disc, so corners stay round.
  def self.outline(alpha)
    @disc ||= begin
      size = OUTLINE * 2 + 1
      rows = Array.new(size) do |y|
        Array.new(size) { |x| ((x - OUTLINE)**2 + (y - OUTLINE)**2 <= OUTLINE**2) ? 255 : 128 }
      end
      Vips::Image.new_from_array(rows)
    end
    (alpha > 127).morph(@disc, :dilate)
  end
  private_class_method :tint, :outline, :brand
end
