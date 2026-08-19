# frozen_string_literal: true

module Admin
  # The three settings that are programme-wide: whether submissions are open,
  # the Hackatime period, and the patch notes. Off the overview, because none
  # of them is something an admin reads — they are things an admin changes, and
  # a page of forms under a page of figures gets scrolled past.
  class ConfigController < BaseController
    def show; end
  end
end
