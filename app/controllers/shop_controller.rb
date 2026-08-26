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
    # The balance, worked out once for the whole page: `spendable_coins` is a
    # SUM over orders, and every card asking it for itself would be a query
    # per tile. The bar shows it and the cards compare against it.
    @coins_held = current_user.spendable_coins
    @gems_held = current_user.spendable_gems
    # Hidden items are still in the shop, marked; that is what hidden means.
    # Only the soft-deleted are gone, and the default scope already hides them.
    # Grouped by what a thing is, then priced within the category: a shopper is
    # after a soldering iron or a laptop grant, not after everything that
    # happens to cost eleven hours.
    #
    # Filtered here rather than in the card: an item this region cannot buy
    # used to reach the view and render nothing, which left the empty grid cell
    # its `<li>` had already taken. Done in Ruby off the loaded relation so the
    # preloaded region rows are the ones read, rather than a join that would
    # throw the preload away.
    # Featured comes after `kind` so the pin is to the top of a category rather
    # than to the top of the book: a featured grant should lead the grants,
    # not push its way into the hardware category. Gemmed items lead the rest
    # under them, because a prize that asks for a gem is the one thing on the
    # page that cannot be bought with hours alone, and it is worth finding
    # before you have the gem rather than after. Featured still outranks it: a
    # pin is somebody's decision, and a gem price is a fact about the item.
    @items = ShopItem.order(:kind).featured_first.gemmed_first.order(:tier, :name)
                     .with_region_data
                     .select { |item| item.region_row(@region)&.available? }
    # The "All" tab is not the other categories opened at once: it is
    # everything in price order, which is the question a shopper with a coin
    # balance is actually asking. Sorted on `price_in` so a flash sale sorts
    # where it is charged rather than where the catalogue put it; the name
    # breaks ties so two prizes at the same price do not swap places between
    # renders.
    #
    # Featured leads here too, and prices sort within the pinned block and the
    # rest separately, so "cheapest first" still reads true either side of it.
    # Gems do not lead here, and that is the point of the tab: it answers
    # "what can I afford", and pushing the one thing coins cannot buy to the
    # top of that answer would be answering a different question.
    @by_price = @items.sort_by { |item| [ item.featured? ? 0 : 1, item.price_in(@region), item.name ] }
    @kinds = ShopItem.kinds.keys
    @script = Dialogue.scenario("shop")
                      .starring(shopkeeper: { name: "Marla", portrait: "/portraits/quill.svg" })
  end
end
