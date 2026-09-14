# frozen_string_literal: true

module Pagination
  extend ActiveSupport::Concern

  private

  def paginate(scope, param: :page, per: Paged::DEFAULT_PER)
    Paged.new(scope, page: params[param], per: per, param: param)
  end
end
