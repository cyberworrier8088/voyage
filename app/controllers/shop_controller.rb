# frozen_string_literal: true

# The shop. One page: the book of items on top, the shopkeeper underneath, and
# nothing hidden behind anything — the dialogue never covers the goods.
#
# The region is the lens over the whole page: prices, availability and the
# detail page all read it. It rides in the URL (so a link to an item carries
# the region it was priced in) and in the session (so coming back keeps it).
class ShopController < ApplicationController
  include ShopRegionSelection
  REGIONS = ShopItemRegion::LABELS

  # The shop owns the whole window: the book is two thirds of it and Marla is
  # the other third, and both are measured against the viewport. Inside the
  # padded column that screen starts below the column's own padding, and the
  # footer hangs underneath it, which between them push Marla's third off the
  # bottom. Same bargain the onboarding scene takes.
  def full_bleed? = true
  def footer? = false

  def show
    @region = chosen_region
    # Hidden items are still on the shelf, marked; that is what hidden means.
    # Only the soft-deleted are gone, and the default scope already hides them.
    # Shelved by what a thing is, then priced within the shelf: a shopper is
    # after a soldering iron or a laptop grant, not after everything that
    # happens to cost eleven hours.
    @items = ShopItem.order(:kind, :tier, :name).with_region_data
    @kinds = ShopItem.kinds.keys
    @script = Dialogue.scenario("shop")
                      .starring(shopkeeper: { name: "Marla", portrait: "/portraits/quill.svg" })
  end
end
