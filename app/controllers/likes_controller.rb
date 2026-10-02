# frozen_string_literal: true

class LikesController < ApplicationController
  include PublicDevlogs

  throttle to: 30, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  before_action :set_devlog

  def create
    current_user.like!(@devlog)
    replace_or_back :like
  rescue ActiveRecord::RecordInvalid => e
    back_to_devlog alert: e.record.errors.full_messages.to_sentence
  rescue ActiveRecord::RecordNotUnique
    replace_or_back :like
  end

  def destroy
    current_user.unlike!(@devlog)
    replace_or_back :like
  end
end
