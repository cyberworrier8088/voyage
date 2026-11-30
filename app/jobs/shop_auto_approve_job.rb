# frozen_string_literal: true

class ShopAutoApproveJob < ApplicationJob
  queue_as :default

  discard_on ActiveRecord::RecordNotFound

  def perform(order_id)
    order = ShopOrder.find(order_id)
    ShopTransactionJob.perform_later(order.id) if order.auto_review!
  end
end
