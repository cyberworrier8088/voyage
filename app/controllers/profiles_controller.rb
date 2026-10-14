# frozen_string_literal: true

# Never shows PII from Hack Club Auth (email, real name, location): these are minors.
class ProfilesController < ApplicationController
  include PublicProfiles

  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    user = own_profile || public_profile
    return unless user

    render_profile(user)
  end

  private

  def own_profile
    return unless signed_in? && current_user.username.present?

    current_user if Usernames.normalize(params[:username]) == current_user.username
  end

  def redirect_to_current_name(user)
    redirect_to profile_path(user.username), status: :moved_permanently
  end

  def render_profile(user)
    @user = user
    @owner = user == current_user
    @pinned = user.badges.pinned
    @approved_count = user.projects.kept.approved.count
    @in_review_count = user.projects.kept.submitted.count
    @ships = paginate(ShipSnapshot.listed.where(projects: { user_id: user.id })
                                  .order(decided_at: :desc, id: :desc)
                                  .includes({ project: :hackatime_links }, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD), per: 12)
    @card_digest = ShareCard.digest_for(user)
    @circuit = user.circuit
    @circuit_members = @circuit&.members&.publicly_visible&.includes(avatar_attachment: :blob)
    @comments = paginate(user.profile_comments.by_authors_in_good_standing.newest_first
                             .includes(author: { avatar_attachment: :blob }), per: 30, param: :notes_page)
    @mentioned = Mention.where(mentioner: @comments.to_a).includes(:mentionable)
                        .group_by(&:mentioner_id).transform_values { |rows| rows.map(&:mentionable).compact }
  end
end
