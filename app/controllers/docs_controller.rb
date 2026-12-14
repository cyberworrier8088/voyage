# frozen_string_literal: true

# Visibility is decided entirely by Doc.visible_to, so a doc outside a reader's audience is not there at all.
class DocsController < ApplicationController
  skip_before_action :require_authentication!
  throttle_reads

  before_action :load_docs

  def index
  end

  def show
    @doc = @docs.find { |doc| doc.slug == params[:slug] }
    return if @doc
    # Signing in may be what makes the doc visible, so an anonymous miss goes to sign-in rather than a 404.
    return require_authentication! unless signed_in?

    raise ActiveRecord::RecordNotFound
  end

  private

  def load_docs
    @docs = Doc.visible_to(current_user).to_a
    @sections = @docs.group_by(&:heading)
    @start = @sections.delete(Doc::START_HEADING) || []
    @sections = { Doc::START_HEADING => @start }.merge(@sections) if @start.any?
  end
end
