# frozen_string_literal: true

class RenameIndiaShopRegion < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE users SET shop_region = 'south_asia' WHERE shop_region = 'india'"
  end

  def down
    execute "UPDATE users SET shop_region = 'india' WHERE shop_region = 'south_asia'"
  end
end
