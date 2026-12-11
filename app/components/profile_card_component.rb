# frozen_string_literal: true

class ProfileCardComponent < Ui::BaseComponent
  def initialize(user:, owner:, pinned:, card_digest:, preview: false)
    @user = user
    @owner = owner
    @pinned = pinned
    @card_digest = card_digest
    @preview = preview
  end

  private

  attr_reader :user, :owner, :pinned, :card_digest, :preview

  def root_data
    preview ? { profile_preview_target: "card" } : share_data
  end

  def preview_target(name) = preview ? { profile_preview_target: name } : {}

  def rung = @rung ||= Keep.rung_for(user.coins)

  def next_level = rung.next_level&.last

  def level_text
    next_level ? "#{helpers.number_with_delimiter(rung.to_go)} to level #{next_level}" : "Top level"
  end

  def level_label
    next_level ? "Level #{user.level}, #{helpers.pluralize(rung.to_go, 'coin')} to level #{next_level}" : "Level #{user.level}, top level"
  end

  def empty_slots = [ Badge::PIN_LIMIT - pinned.size, 0 ].max

  def share_data
    return {} unless user.profile_visible?

    { controller: "share", share_url_value: helpers.profile_url(user.username),
      share_card_value: helpers.profile_card_path(user.username, v: card_digest) }
  end

  def people_lists
    return [] unless owner && !preview

    followers = PeopleList.count(PeopleList.followers(user))
    [
      { kind: "followers", count: followers, label: "follower".pluralize(followers),
        path: helpers.profile_followers_path(user.username) },
      { kind: "following", count: PeopleList.count(PeopleList.following(user)), label: "following",
        path: helpers.profile_following_path(user.username) }
    ]
  end

  def slack_url =helpers.signed_in? && helpers.slack_profile_url(user)
end
