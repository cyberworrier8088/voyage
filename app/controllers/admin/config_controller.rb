# frozen_string_literal: true

module Admin
  # Programme-wide settings (submissions open?, Hackatime period, patch
  # notes) — split from the overview page since these are edited, not read.
  class ConfigController < BaseController
    def show; end
  end
end
