# frozen_string_literal: true

# The note a fulfiller can leave for the buyer, set when the order is marked
# fulfilled: a tracking number, or when to expect it. Separate from
# `admin_note`, which the buyer never sees.
class AddExternalNoteToShopOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :shop_orders, :external_note, :text
  end
end
