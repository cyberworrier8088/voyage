# frozen_string_literal: true

# Helpers for `.slack_message.slocks` templates. Anything a person typed goes through `slack_escape` or `slack_quote`.
module SlackHelper
  # Slack rejects the whole message when a section's text is over 3000 characters.
  SECTION_LIMIT = 3000

  # Slack mrkdwn reads `<...>` as a link or mention, so user-written text escapes these three.
  def slack_escape(text) = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")

  def slack_quote(text, label: nil)
    quoted = ">#{slack_escape(text.to_s.strip).gsub("\n", "\n>")}"
    (label ? "*#{label}*\n#{quoted}" : quoted).truncate(SECTION_LIMIT)
  end

  def slack_lines(lines) = lines.map { |line| "✨ #{slack_escape(line)}" }.join("\n")

  def slack_url(path)
    return path if path.start_with?("http://", "https://")

    "#{Rails.application.config.app_url}#{path}"
  end

  def slack_link(path, label) = "<#{slack_url(path)}|#{label}>"

  def slack_title(project) = "*#{slack_escape(project.title)}*"

  def slack_amount(count, noun) = "#{count} #{noun.pluralize(count)}"

  def slack_order_summary(order)
    options = order.option_values.any? ? " (#{order.option_values.join(', ')})" : ""
    slack_escape("#{order.quantity} × #{order.item_name}#{options}")
  end
end
