# frozen_string_literal: true

module Palette
  SOURCE = Rails.root.join("app/assets/tailwind/application.css")

  TOKEN = /--color-([a-z0-9-]+):\s*(#[0-9a-fA-F]{3,8})/

  def self.[](token)
    table.fetch(token) { raise KeyError, "no --color-#{token} in #{SOURCE}" }
  end

  def self.table
    @table ||= SOURCE.read.scan(TOKEN).to_h.freeze
  end
end
