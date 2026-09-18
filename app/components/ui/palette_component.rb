# frozen_string_literal: true

module Ui
  class PaletteComponent < BaseComponent
    private

    def pages
      [
        [ "Admin dashboard", helpers.admin_root_path ],
        [ "Users", helpers.admin_users_path ],
        [ "Projects", helpers.admin_projects_path ],
        [ "Campaigns", helpers.admin_campaigns_path ],
        [ "Docs", helpers.admin_docs_path ],
        [ "Shop items", helpers.admin_shop_items_path ],
        [ "Shop orders", helpers.admin_shop_orders_path ],
        [ "Fulfilment", helpers.fulfilment_root_path ],
        [ "Review queue", helpers.review_root_path ],
        [ "Error reports", helpers.admin_error_reports_path ],
        [ "Config", helpers.admin_config_path ]
      ]
    end
  end
end
