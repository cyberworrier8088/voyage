# frozen_string_literal: true

# The multi-select for linking Hackatime projects to a submission.
#
# Three states, because all three happen in practice:
#   - not connected        → prompt the OAuth handshake
#   - connected, no data   → Hackatime returned nothing for this window
#   - connected, has data  → checkbox list, pre-ticked from existing links
#
# Every hour shown here is already scoped to the user's admin-set start date;
# `start_on` is displayed so nobody has to guess why a total looks low.
class HackatimePickerComponent < Ui::BaseComponent
  FIELD_NAME = "project[hackatime_project_names][]"

  # Id of the connect-to-Hackatime form, rendered outside this component (see template).
  CONNECT_FORM_ID = "hackatime_connect"

  # `connectable: false` when viewer isn't the account owner (e.g. admin
  # editing someone else's submission) — otherwise the OAuth handshake would
  # link the admin's own account.
  def initialize(available:, selected: [], connected: true, start_on: nil, connectable: true)
    @available = Array(available)
    @selected = Array(selected).map(&:to_s)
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

  # Names that are linked but no longer come back from Hackatime, whether renamed or
  # deleted upstream. Keep them tickable so saving the form does not silently
  # drop the link.
  def orphaned = selected - available.map(&:name)

  def window_note
    return "Counting all logged time. No start date is set yet." if start_on.blank?

    "Only time logged on or after #{start_on.strftime('%-d %B %Y')} counts."
  end
end
