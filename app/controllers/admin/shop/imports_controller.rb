# frozen_string_literal: true

module Admin
  module Shop
    class ImportsController < BaseController
      def new
        @import = ShopImport.new(file: nil, actor: current_user)
      end

      def create
        fields = params.fetch(:import, {}).permit(:file, :replace_images)
        @import = ShopImport.new(file: fields[:file], actor: current_user, replace_images: fields[:replace_images] == "1")

        if @import.run
          redirect_to admin_shop_items_path, notice: "Shop imported: #{@import.summary}"
        else
          render :new, status: :unprocessable_content
        end
      end
    end
  end
end
