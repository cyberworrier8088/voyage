# frozen_string_literal: true

module Admin
  class DocsController < BaseController
    before_action :set_doc, only: %i[edit update destroy move]

    def index
      @docs = paginate(Doc.in_order.includes(:updated_by), per: 50)
      by_heading = Doc.in_order.pluck(:heading, :id).group_by(&:first).values
      @first_ids = by_heading.map { |rows| rows.first.last }.to_set
      @last_ids = by_heading.map { |rows| rows.last.last }.to_set
    end

    def move
      offset = { "up" => -1, "down" => 1 }[params[:direction]]
      @doc.move(offset) if offset
      redirect_to admin_docs_path(page: params[:page].presence), status: :see_other
    end

    def new
      @doc = Doc.new(heading: params[:heading])
    end

    def create
      @doc = Doc.new(doc_params.merge(updated_by: current_user))
      @doc.position = Doc.next_position(@doc.heading)

      if @doc.save
        AdminAction.record(actor: current_user, target: @doc, action: "doc.created")
        redirect_to admin_docs_path, notice: "#{@doc.title} saved#{" as a draft" if @doc.draft?}."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit
    end

    def update
      @doc.assign_attributes(doc_params.merge(updated_by: current_user))
      @doc.position = Doc.next_position(@doc.heading) if @doc.heading_changed?

      if @doc.save
        AdminAction.record(actor: current_user, target: @doc, action: "doc.updated",
                           changes: AdminAction.diff(@doc, %w[title slug heading audience public_access published]))
        redirect_to admin_docs_path, notice: "#{@doc.title} updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @doc.destroy!
      AdminAction.record(actor: current_user, target: current_user, action: "doc.destroyed",
                         changes: { "title" => { "from" => @doc.title, "to" => nil } })
      redirect_to admin_docs_path, status: :see_other, notice: "#{@doc.title} removed."
    end

    private

    def set_doc = @doc = Doc.find_by!(slug: params[:id])

    def doc_params
      params.expect(doc: [ :title, :slug, :heading, :audience, :public_access, :published, :body, :cover,
                           :help_topic, :help_summary, :help_detail ])
    end
  end
end
