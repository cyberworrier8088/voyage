# frozen_string_literal: true

# Same canvas and owner colours as the profile card, with the project's
# title, blurb and screenshot in place of the portrait and ledger.
class ProjectShareCard < ShareCard
  VERSION = 1

  def self.digest_for(project)
    owner = project.user
    Digest::SHA256.hexdigest([
      ShareCard::VERSION, VERSION, project.id, project.title, project.description,
      owner.username, owner.card_color, owner.sigil,
      project.screenshot.attached? && project.screenshot.blob&.checksum
    ].join("\0"))[0, 16]
  end

  def initialize(project)
    @project = project
    super(project.user)
  end

  def to_png
    render
  rescue Error
    raise unless @screenshot_drawn

    Rails.logger.warn("[share-card] redrawing project #{project.id} without its screenshot")
    @screenshot_drawn = false
    @skip_screenshot = true
    render
  end

  private

  attr_reader :project

  def command
    [ self.class.binary ] + ground + logo + panel + screenshot + headline + blurb + footer + [ "png:-" ]
  end

  SHOT_W = 400
  SHOT_H = 280
  SHOT_X = 730
  SHOT_Y = 215
  FRAME = 4

  # Letterboxed into a fixed dark frame so the border can be drawn at a known place.
  def screenshot
    file = screenshot_path
    return [] unless file

    [ "(", file, "-resize", "#{SHOT_W}x#{SHOT_H}", "-background", colour("ink-900"),
      "-gravity", "Center", "-extent", "#{SHOT_W}x#{SHOT_H}", ")",
      "-gravity", "NorthWest", "-compose", "over", "-geometry", "+#{SHOT_X}+#{SHOT_Y}", "-composite" ] +
      stroke(colour("ink-900"), FRAME) +
      draw("rectangle #{SHOT_X - FRAME / 2},#{SHOT_Y - FRAME / 2} #{SHOT_X + SHOT_W + FRAME / 2},#{SHOT_Y + SHOT_H + FRAME / 2}")
  end

  def screenshot_path
    return if @skip_screenshot || !project.screenshot.attached?
    # AVIF is an allowed upload but not an allowed ImageMagick coder.
    return unless (extension = EXTENSIONS[project.screenshot.content_type])

    file = Tempfile.new([ "screenshot", extension ], binmode: true)
    tempfiles << file
    file.write(project.screenshot.download)
    file.flush
    @screenshot_drawn = true
    file.path
  rescue StandardError => e
    Rails.logger.warn("[share-card] screenshot unreadable for project #{project.id}: #{e.message}")
    nil
  end

  TITLE_X = PORTRAIT_X
  TITLE_Y = 120
  TITLE_W = 600

  def headline
    title_box + text(HEAVY, 30, ink, TITLE_X, TITLE_Y + title_size + 18, "by #{owner_name}")
  end

  def title_box
    [ "(", "-size", "#{TITLE_W}x#{title_size + 16}", "xc:none" ] +
      text(HEAVY, title_size, ink, 0, 0, title) +
      [ ")", "-gravity", "NorthWest", "-compose", "over", "-geometry", "+#{TITLE_X}+#{TITLE_Y}", "-composite" ]
  end

  def title = @title ||= fit(clean(project.title).presence || "Untitled project", 32)

  def title_size
    case title.length
    when 0..16 then 60
    when 17..24 then 46
    else 36
    end
  end

  def owner_name
    name = clean(user.username)
    name.present? ? "@#{fit(name, 24)}" : fit(Keep::NAME, 24)
  end

  BLURB_SIZE = 26
  BLURB_LINE = 36
  BLURB_CHARS = 44
  BLURB_LINES = 3

  def blurb
    y = TITLE_Y + title_size + 76
    wrap(clean(project.description), BLURB_CHARS, BLURB_LINES).each_with_index.flat_map do |line, i|
      text(BODY, BLURB_SIZE, ink_muted, TITLE_X, y + i * BLURB_LINE, line)
    end
  end

  def wrap(body, chars, max_lines)
    lines = body.split.each_with_object([ +"" ]) do |word, acc|
      word = fit(word, chars)
      if acc.last.empty? then acc.last << word
      elsif acc.last.length + 1 + word.length <= chars then acc.last << " " << word
      else acc << word.dup
      end
    end
    lines.shift if lines.first.empty?
    return lines if lines.length <= max_lines

    lines.first(max_lines).tap { |kept| kept[-1] = "#{kept[-1][0, chars - 1].strip}…" }
  end

  def footer
    text(HEAVY, 28, ink, TITLE_X, FOOTER_Y, "Check out my project on #{Keep::NAME}!") +
      text(BODY, 24, ink_muted, TITLE_X, FOOTER_Y + 42, "#{host} · #{Keep::TAGLINE}")
  end
end
