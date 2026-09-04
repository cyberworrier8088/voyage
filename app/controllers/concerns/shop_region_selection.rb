# frozen_string_literal: true

# Which region tab the shop is priced in, in order of authority: URL param,
# then session, then the country Hack Club Auth reported. Shared by the
# category and item pages so they can't drift apart.
module ShopRegionSelection
  extend ActiveSupport::Concern

  private

  def chosen_region
    asked = params[:region].presence_in(ShopItemRegion::LABELS.keys) ||
            session[:shop_region].presence_in(ShopItemRegion::LABELS.keys) ||
            ShopItemRegion.region_for_country(current_user.country)
    session[:shop_region] = asked
    asked
  end
end
