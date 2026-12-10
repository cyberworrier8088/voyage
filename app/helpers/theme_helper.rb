# frozen_string_literal: true

module ThemeHelper
  THEMES = { "light" => "Light", "dark" => "Dark", "system" => "System" }.freeze
  THEME_COLORS = { "light" => "#f3eedb", "dark" => "#170d27" }.freeze

  # A cookie rather than a user column, so the theme also applies when signed out and the server can render it.
  def theme_choice
    THEMES.key?(cookies[:theme]) ? cookies[:theme] : "system"
  end

  # nil leaves the colour scheme to prefers-color-scheme. landing.css has no dark colours, so its pages set :forced_theme.
  def theme_attribute
    return content_for(:forced_theme) if content_for?(:forced_theme)

    theme_choice unless theme_choice == "system"
  end

  # color-scheme in a meta tag paints the page background dark before the stylesheet loads.
  def theme_color_tags
    scheme = tag.meta(name: "color-scheme", content: theme_attribute || "light dark")
    return safe_join([scheme, tag.meta(name: "theme-color", content: THEME_COLORS.fetch(theme_attribute))]) if theme_attribute

    safe_join([scheme, *THEME_COLORS.map do |name, color|
      tag.meta(name: "theme-color", content: color, media: "(prefers-color-scheme: #{name})")
    end])
  end

  def theme_picker(id:)
    tag.div(class: "theme-picker", role: "radiogroup", aria: { labelledby: "#{id}-label" },
            data: { controller: "theme" }) do
      safe_join(THEMES.map do |value, label|
        tag.label(class: "theme-picker__option") do
          radio_button_tag(id, value, theme_choice == value, id: "#{id}-#{value}",
                           class: "theme-picker__input", data: { action: "theme#choose" }) + label
        end
      end)
    end
  end
end
