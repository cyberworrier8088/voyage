# frozen_string_literal: true

namespace :og do
  desc "Regenerate public/og.jpg from the landing hero art, logo and Keep::TAGLINE. HOST overrides the address shown."
  task build: :environment do
    width = Keep::OG_WIDTH
    height = Keep::OG_HEIGHT
    hero = ShareCard::HERO
    logo = ShareCard::LOGO
    out = Rails.root.join("public", Keep::OG_IMAGE_URL.delete_prefix("/")).to_s
    font = ShareCard::FONT_DIR.join("BalsamiqSans-Bold.ttf").to_s
    dark = Palette["ink-900"]
    paper = Palette["paper-50"]
    grape = Palette["grape-700"]
    host = ENV.fetch("HOST", "voyage.hackclub.com")
    call = "Sign up at #{host} and start your voyage today."

    margin = 64
    logo_width = 540
    logo_y = 150
    tagline_size = 56
    tagline_y = height - 170

    system(ShareCard.binary,
      hero, "-resize", "#{width}x#{height}^", "-gravity", "Center", "-extent", "#{width}x#{height}",
      "(", "-size", "#{width}x#{height}", "gradient:none-#{dark}", "-channel", "A", "-evaluate", "Multiply", "0.7", "+channel", ")",
      "-compose", "over", "-composite",
      "(", "-size", "#{height}x#{width}", "gradient:#{dark}-none", "-rotate", "90", "-channel", "A", "-evaluate", "Multiply", "0.45", "+channel", ")",
      "-compose", "over", "-composite",
      "(", logo, "-background", "none", "-resize", "#{logo_width}x", ")",
      "-gravity", "NorthWest", "-geometry", "+#{margin}+#{logo_y}", "-composite",
      "-font", font, "-pointsize", tagline_size.to_s, "-stroke", "none",
      "-fill", grape, "-annotate", "+#{margin}+#{tagline_y + 4}", Keep::TAGLINE,
      "-fill", paper, "-annotate", "+#{margin}+#{tagline_y}", Keep::TAGLINE,
      "-pointsize", "28",
      "-annotate", "+#{margin}+#{tagline_y + 80}", call,
      "-quality", "88", "-strip", out) or abort "magick failed"

    puts "wrote #{out}"
  end
end
