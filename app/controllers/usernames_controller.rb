# frozen_string_literal: true

class UsernamesController < ApplicationController
  def update
    if current_user.rename!(params.expect(user: [ :username ])[:username])
      redirect_to settings_path(tab: "profile"), notice: "Username is now #{current_user.display_name}."
    else
      reject_form(current_user.errors.full_messages.to_sentence, settings_path(tab: "profile"))
    end
  end
end
