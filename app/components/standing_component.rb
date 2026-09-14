# frozen_string_literal: true

class StandingComponent < Ui::BaseComponent
  def initialize(user:)
    @user = user
  end

  private

  attr_reader :user

  def coins = @coins ||= user.coins

  def rank = user.rank

  def rung = @rung ||= Keep.rung_for(coins)

  def next_name = rung.next_rank&.last
end
