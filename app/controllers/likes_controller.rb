# frozen_string_literal: true

class LikesController < ApplicationController
  include PublicDevlogs

  throttle to: 30, within: 1.minute, only: :create, name: "minute", by: -> { current_user.id }, with: -> { throttled_form }
  throttle to: 300, within: 1.hour, only: :create, name: "hour", by: -> { current_user.id }, with: -> { throttled_form }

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
