# frozen_string_literal: true

# What an item *is*, as opposed to what it costs. `tier` is the price band the
# catalogue was built around and the shop's categories were keyed on it, which put
# a soldering iron and a shark plush on the same category because both are cheap.
# `kind` is the category: hardware, tools, computers, fun stuff, grants.
#
# Nothing derives the kind, so an admin picks it on the item form
# (`app/views/admin/shop/items/_form.html.erb`). The default here is the
# plurality answer, so an item added before anyone picks a kind lands somewhere
# sane rather than nowhere.
class AddKindToShopItems < ActiveRecord::Migration[8.0]
  def change
    add_column :shop_items, :kind, :integer, null: false, default: 0
  end
end
