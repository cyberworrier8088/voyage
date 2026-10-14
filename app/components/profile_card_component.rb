# frozen_string_literal: true

class ProfileCardComponent < Ui::BaseComponent
  def initialize(user:, owner:, pinned:, card_digest:)
    @user = user
    @owner = owner
    @pinned = pinned
    @card_digest = card_digest
  end

  private

  attr_reader :user, :owner, :pinned, :card_digest

  def rung = @rung ||= Keep.rung_for(user.coins)

  def next_name = rung.next_rank&.last

  def rank_text
    next_name ? "#{helpers.number_with_delimiter(rung.to_go)} to #{next_name}" : "Top rank"
  end

  def rank_label
    next_name ? "#{user.rank}, #{helpers.pluralize(rung.to_go, 'coin')} to #{next_name}" : "#{user.rank}, top rank"
  end

  def empty_slots = [ Badge::PIN_LIMIT - pinned.size, 0 ].max

  def share_data
    return {} unless user.profile_visible?

    { controller: "share", share_url_value: helpers.profile_url(user.username),
      share_card_value: helpers.profile_card_path(user.username, v: card_digest) }
  end

  def slack_url = helpers.signed_in? && helpers.slack_profile_url(user)
end
