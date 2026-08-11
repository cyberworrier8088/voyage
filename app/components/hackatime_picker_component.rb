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

  def initialize(available:, selected: [], connected: true, start_on: nil)
    @available = Array(available)
    @selected = Array(selected).map(&:to_s)
    @connected = connected
    @start_on = start_on
  end

  private

  attr_reader :available, :selected, :connected, :start_on

  def connected? = connected

  def any? = available.any?

  def checked?(name) = selected.include?(name.to_s)

  # Names that are linked but no longer come back from Hackatime — renamed or
  # deleted upstream. Keep them tickable so saving the form does not silently
  # drop the link.
  def orphaned = selected - available.map(&:name)

  def window_note
    return "Counting all logged time — no start date is set for you yet." if start_on.blank?

    "Only time logged on or after #{start_on.strftime('%-d %B %Y')} counts."
  end
end
