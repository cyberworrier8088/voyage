# frozen_string_literal: true

class DevlogDraftsController < ApplicationController
  def update
    project = current_user.projects.find(params[:project_id])
    attrs = draft_params
    draft = project.reload_devlog_draft || project.build_devlog_draft
    draft.assign_attributes(attrs)

    if draft.blank_contents?
      draft.destroy if draft.persisted?
      head :no_content
    elsif save(project, draft, attrs)
      head :no_content
    else
      head :unprocessable_content
    end
  end

  private

  # No `lapse_ids` key means the Lapse picker never loaded, so the saved choice stays.
  def draft_params
    attrs = params.require(:devlog).permit(:body, :link, lapse_ids: [], lapse_kinds: {})
    attrs[:lapse_ids] = attrs[:lapse_ids].compact_blank.uniq if attrs.key?(:lapse_ids)
    if attrs.key?(:lapse_kinds)
      attrs[:lapse_kinds] = attrs[:lapse_kinds].to_h.select do |id, kind|
        attrs.fetch(:lapse_ids, []).include?(id) && LapseClassification.kind_names.include?(kind)
      end
    end
    attrs
  end

  # Two tabs can create the first draft at once; the unique index lets only one win, so the loser updates it.
  def save(project, draft, attrs)
    draft.save
  rescue ActiveRecord::RecordNotUnique
    project.reload_devlog_draft&.update(attrs)
  end
end
