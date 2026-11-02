# frozen_string_literal: true

module Admin
  class DocsController < BaseController
    before_action :set_doc, only: %i[edit update destroy]

    def index
      @docs = paginate(Doc.in_order.includes(:updated_by), per: 50)
    end

    def new
      @doc = Doc.new(heading: params[:heading])
    end

    def create
      @doc = Doc.new(doc_params.merge(updated_by: current_user))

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
      if @doc.update(doc_params.merge(updated_by: current_user))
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
      params.expect(doc: [ :title, :slug, :heading, :audience, :position, :public_access, :published, :body, :cover ])
    end
  end
end
