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

  # The id of the connect-to-Hackatime form, which the page embedding this
  # component has to render outside its own form. See the template.
  CONNECT_FORM_ID = "hackatime_connect"

  # `connectable:` is false when the person looking at the form is not the
  # person whose Hackatime account it is, such as an admin editing somebody else's
  # submission. Offering them the handshake there would connect the admin's
  # own account to somebody else's page.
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
