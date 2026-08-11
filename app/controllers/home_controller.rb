# frozen_string_literal: true

# The front gate. Signed-out visitors get the pitch and a sign-in button;
# signed-in ones are sent straight to their submissions.
class HomeController < ApplicationController
  skip_before_action :require_authentication!, only: :show

  def show
    redirect_to projects_path if signed_in?
  end
end
