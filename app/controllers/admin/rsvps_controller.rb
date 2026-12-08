# frozen_string_literal: true

module Admin
  class RsvpsController < BaseController
    def index
      @rsvps = paginate(Rsvp.order(created_at: :desc, id: :desc), per: 100)
      # User emails aren't normalized; RSVP emails are lowercase.
      @users = User.where("LOWER(email) IN (?)", @rsvps.map(&:email)).index_by { it.email.downcase }
    end
  end
end
