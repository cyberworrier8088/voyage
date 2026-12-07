# frozen_string_literal: true

# Region priority: URL param, then session, then the member's home region.
module ShopRegionSelection
  extend ActiveSupport::Concern

  private

  def chosen_region
    asked = params[:region].presence_in(ShopItemRegion::LABELS.keys) ||
            session[:shop_region].presence_in(ShopItemRegion::LABELS.keys) ||
            current_user&.home_region || ShopItemRegion.region_for_country(nil)
    session[:shop_region] = asked
    asked
  end
end
