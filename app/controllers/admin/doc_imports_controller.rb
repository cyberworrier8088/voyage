# frozen_string_literal: true

module Admin
  class DocImportsController < BaseController
    def new
      @import = DocImport.new(files: [], actor: current_user)
    end

    def create
      @import = DocImport.new(files: params.fetch(:import, {}).permit(files: [])[:files], actor: current_user)

      if @import.run
        redirect_to admin_docs_path, notice: "Docs imported: #{@import.summary}"
      else
        render :new, status: :unprocessable_content
      end
    end
  end
end
