# frozen_string_literal: true

# Puts a list on pages. See Paged.
module Pagination
  extend ActiveSupport::Concern

  private

  def paginate(scope, param: :page, per: Paged::DEFAULT_PER)
    Paged.new(scope, page: params[param], per: per, param: param)
  end
end
