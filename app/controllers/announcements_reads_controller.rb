# frozen_string_literal: true

class AnnouncementsReadsController < ApplicationController
  def create
    current_user.update!(announcements_read_at: Time.current)
    head :no_content
  end
end
