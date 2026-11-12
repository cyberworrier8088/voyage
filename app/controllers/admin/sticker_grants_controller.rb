# frozen_string_literal: true

module Admin
  class StickerGrantsController < BaseController
    def create
      user = User.find(params[:user_id])
      grant = user.sticker_grants.new(key: params.expect(grant: [ :key ])[:key], actor: current_user)

      if grant.save
        AdminAction.record(actor: current_user, target: user, action: "user.sticker_granted",
                           changes: { "sticker" => { "from" => nil, "to" => grant.key } })
        redirect_to admin_user_path(user), notice: "Granted #{grant.entry.name}."
      else
        redirect_to admin_user_path(user), alert: grant.errors.full_messages.to_sentence
      end
    rescue ActiveRecord::RecordNotUnique
      redirect_to admin_user_path(user), alert: "They already have that sticker."
    end

    def destroy
      user = User.find(params[:user_id])
      grant = user.sticker_grants.find(params[:id])
      grant.destroy!
      AdminAction.record(actor: current_user, target: user, action: "user.sticker_revoked",
                         changes: { "sticker" => { "from" => grant.key, "to" => nil } })
      redirect_to admin_user_path(user), notice: "Revoked #{grant.entry&.name || grant.key}."
    end
  end
end
