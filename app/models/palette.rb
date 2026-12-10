# frozen_string_literal: true

module Palette
  SOURCE = Rails.root.join("app/assets/tailwind/application.css")

  # Share cards are always drawn in the light theme, so a light-dark() token gives its first value.
  TOKEN = /--color-([a-z0-9-]+):\s*(?:light-dark\(\s*)?(#[0-9a-fA-F]{3,8})/

  def self.[](token)
    table.fetch(token) { raise KeyError, "no --color-#{token} in #{SOURCE}" }
  end

  def self.table
    @table ||= SOURCE.read.scan(TOKEN).to_h.freeze
  end
end
