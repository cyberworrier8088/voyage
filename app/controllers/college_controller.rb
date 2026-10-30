# frozen_string_literal: true

class CollegeController < ApplicationController
  skip_before_action :require_authentication!

  def show
  end

  private

  def landing? = true

  def dock_links? = false

  def promo_in_band? = false

  def full_bleed? = true
end
