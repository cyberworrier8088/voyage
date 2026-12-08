# frozen_string_literal: true

class HackatimePickerComponent < Ui::BaseComponent
  FIELD_NAME = "project[hackatime_project_names][]"

  CONNECT_FORM_ID = "hackatime_connect"

  # `connectable: false` when viewer isn't the account owner (e.g. admin editing someone
  # else's submission), otherwise the OAuth handshake would link the admin's own account.
  def initialize(available:, selected: [], connected: true, start_on: nil, connectable: true)
    @available = Array(available)
    @selected = Array(selected).map(&:to_s).reject(&:blank?)
    @connected = connected
    @start_on = start_on
    @connectable = connectable
  end

  private

  attr_reader :available, :selected, :connected, :start_on

  def connected? = connected

  def connectable? = @connectable

  def any? = available.any?

  def checked?(name) = selected.include?(name.to_s)

  # Keeps names no longer returned by Hackatime tickable, so saving the form doesn't silently drop the link.
  def orphaned = selected - available.map(&:name)

  def window_note
    return "Counting all logged time. No start date is set yet." if start_on.blank?

    "Only time logged on or after #{start_on.strftime('%-d %B %Y')} counts."
  end
end
