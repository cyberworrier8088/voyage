# frozen_string_literal: true

class DevlogDraftAttachmentsController < ApplicationController
  before_action :set_project

  throttle to: 20, within: 1.minute, only: :create, by: -> { current_user.id }, with: -> { head :too_many_requests }

  def create
    files = Array(params[:media]).grep(ActionDispatch::Http::UploadedFile)
    return head :bad_request if files.empty?

    draft = DevlogDraft.for(@project)
    if draft.media.attach(files)
      render_media(draft)
    else
      error = draft.errors.full_messages_for(:media).first
      render_media(draft.reload, error:, status: :unprocessable_content)
    end
  end

  def destroy
    draft = @project.devlog_draft or raise ActiveRecord::RecordNotFound
    draft.media.find(params[:id]).purge
    draft.reload
    draft.destroy! if draft.blank_contents?
    render_media(draft.destroyed? ? nil : draft)
  end

  private

  def set_project = @project = current_user.projects.find(params[:project_id])

  def render_media(draft, error: nil, status: :ok)
    render turbo_stream: turbo_stream.replace("devlog_draft_media", partial: "devlog_drafts/media",
                                                                    locals: { project: @project, draft:, error: }),
           status:
  end
end
