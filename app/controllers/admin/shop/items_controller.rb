# frozen_string_literal: true

module Admin
  module Shop
    # The catalogue's back office. Region prices, sources, options and sales
    # are all edited from one form, and every save that moved something lands
    # in the item's version history.
    class ItemsController < BaseController
      before_action :set_item, only: %i[show edit update destroy sale end_sale versions]

      # What an admin can narrow the catalogue by, and what they can order it
      # by. Both are whitelists read straight off these hashes, so a hand-typed
      # `?sort=drop+table` is simply not one of the options.
      SHOWING = {
        "" => "Everything",
        "featured" => "Featured",
        "gemmed" => "Costs gems",
        "sold_out" => "Sold out",
        "nowhere" => "Priced nowhere"
      }.freeze

      SORTS = {
        "category" => "Category order",
        "name" => "Name, A to Z",
        "cheapest" => "Cheapest first",
        "dearest" => "Dearest first",
        "stock" => "Least stock first",
        "newest" => "Newest first"
      }.freeze

      def index
        @region = params[:region] if ShopItemRegion.regions.key?(params[:region])
        @total = ::ShopItem.count
        @items = sorted(filtered(::ShopItem.with_region_data))
      end

      def show
        @sales = @item.shop_sales.order(:starts_at)
        @orders = @item.shop_orders.newest_first.limit(20).includes(:user)
      end

      def new
        @item = ::ShopItem.new
        # Nine blank region rows so the form shows every tab an admin can price,
        # and one blank source and option set, which is how rows get added
        # without JavaScript: fill in the blanks and save.
        ShopItemRegion.regions.each_key { |key| @item.shop_item_regions.build(region: key) }
        @item.shop_item_sources.build
        @item.shop_item_options.build.shop_option_values.build
      end

      def create
        @item = ::ShopItem.new(item_params)

        if @item.save
          apply_regions!
          redirect_to admin_shop_item_path(@item), notice: "Item added to the shop."
        else
          fill_missing_regions
          @item.shop_item_sources.build
          render :new, status: :unprocessable_content
        end
      end

      def edit
        fill_missing_regions
        @item.shop_item_sources.build
        @item.shop_item_options.build.shop_option_values.build
      end

      def update
        @item.assign_attributes(item_params)
        changed = @item.changed.dup

        if @item.save
          nested_changes = apply_regions!
          @item.record_version!(actor: current_user,
                                diff: @item.tracked_changes.merge(nested_changes))
          redirect_to admin_shop_item_path(@item), notice: "Item updated."
        else
          fill_missing_regions
          @item.shop_item_sources.build
          render :edit, status: :unprocessable_content
        end
      end

      def destroy
        # Any order bars removal, not only a waiting one: the association is
        # restrict_with_error, so a delete past this guard would 500 anyway.
        # The UI hides the button in both cases; this catches a crafted post.
        if @item.shop_orders.any?
          return redirect_to admin_shop_item_path(@item),
                             alert: "It has orders on record, so it can't be removed. " \
                                    "Set it to unavailable instead."
        end

        @item.destroy!
        redirect_to admin_shop_items_path, status: :see_other, notice: "Item removed."
      end

      # A flash sale: one price for a window. Ending one early just closes the
      # window; it stays in the history either way.
      def sale
        @sale = @item.shop_sales.create!(sale_params)
        @item.record_version!(actor: current_user, diff: {
          "sale" => { "from" => nil,
                      "to" => "#{@sale.coins} coins until #{@sale.ends_at.strftime('%d %b %Y %H:%M')}" }
        })
        redirect_to admin_shop_item_path(@item), notice: "Sale is on."
      rescue ActiveRecord::RecordInvalid => e
        redirect_to admin_shop_item_path(@item), alert: e.record.errors.full_messages.to_sentence
      end

      def end_sale
        sale = @item.shop_sales.live.find_by(id: params[:sale_id]) ||
               @item.active_sale
        return redirect_to admin_shop_item_path(@item), alert: "No sale is running." if sale.nil?

        sale.update!(ends_at: Time.current)
        @item.record_version!(actor: current_user,
                              diff: { "sale" => { "from" => "#{sale.coins} coins", "to" => "ended" } })
        redirect_to admin_shop_item_path(@item), notice: "Sale ended."
      end

      def versions
        @versions = @item.shop_item_versions.includes(:actor).limit(100)
      end

      private

      def set_item = @item = ::ShopItem.find(params[:id])

      def filtered(items)
        items = items.named_like(search_term(params[:q])) if params[:q].present?
        items = items.where(kind: params[:kind]) if ::ShopItem.kinds.key?(params[:kind])
        items = items.where(tier: params[:tier]) if ::ShopItem.tiers.key?(params[:tier])
        items = items.where(status: params[:status]) if ::ShopItem.statuses.key?(params[:status])
        items = items.sells_in(@region) if @region

        case params[:show]
        when "featured" then items.featured
        when "gemmed" then items.gemmed
        when "sold_out" then items.sold_out
        when "nowhere" then items.sold_nowhere
        else items
        end
      end

      def sorted(items)
        case params[:sort]
        when "name" then items.order(:name)
        when "newest" then items.order(created_at: :desc, id: :desc)
        # Unlimited stock is a NULL, and it is the opposite of "running low":
        # it belongs at the far end rather than wherever the database puts
        # nulls by default.
        when "stock" then items.order(Arel.sql("stock ASC NULLS LAST"), :name)
        when "cheapest" then by_price(items, descending: false)
        when "dearest" then by_price(items, descending: true)
        else items.order(:kind, :tier, :name)
        end
      end

      # Price is not a column. It is hours on a region row times a rate, with a
      # sale allowed to override it and nine regions to choose between, so
      # ordering it in SQL would mean teaching the database the same rules that
      # ShopItem already knows. The catalogue is dozens of rows and every
      # region row is preloaded by `with_region_data`, so it is sorted here.
      #
      # An item nobody can buy anywhere has no price to sort on, and it sits at
      # the bottom whichever way round the list is: it is not the dearest.
      def by_price(items, descending:)
        items.to_a.sort_by do |item|
          coins = item.list_price(@region)
          [ coins.nil? ? 1 : 0, coins.nil? ? 0 : (descending ? -coins : coins), item.name ]
        end
      end

      def item_params
        params.expect(shop_item: [ :name, :tier, :kind, :description, :image, :image_url, :stock, :status,
                                   :featured, :gem_cost, :fulfilment_instructions,
                                   { shop_item_sources_attributes: [ [ :id, :region, :vendor, :url, :_destroy ] ],
                                     shop_item_options_attributes: [
                                       [ :id, :name, :position, :_destroy,
                                         { shop_option_values_attributes: [ [ :id, :label, :available, :position, :_destroy ] ] } ]
                                     ] } ])
      end

      def sale_params
        params.expect(shop_sale: [ :coins, :label, :starts_at, :ends_at ])
      end

      # The nine regions arrive as `regions[<key>]` with available/hours/reason.
      # Upsert what is available, keep (or write) a verdict row for what is not,
      # and drop rows for regions nobody mentioned. The diff this produces goes
      # into the version trail beside the item's own column changes.
      def apply_regions!
        submitted = params.expect(shop_item: [ { regions: Hash } ])[:regions].to_h
        changes = {}

        ShopItemRegion.regions.each_key do |key|
          fields = submitted[key.to_s]
          next if fields.nil?

          row = @item.shop_item_regions.find_or_initialize_by(region: key)
          was = row.available? ? "#{row.hours}h" : row.unavailable_reason

          if fields[:available] == "1"
            hours = fields[:hours].to_i
            if hours < 1
              # A ticked box with no (or a nonsense) price is not an offer at
              # zero coins. Keep the region closed and say why, so a typo can
              # never turn into free stock or a divide-by-zero at the till.
              row.hours = 0
              row.unavailable_reason = "Needs a price before it can be offered"
            else
              row.hours = hours
              row.unavailable_reason = nil
            end
          else
            row.hours ||= 0
            row.unavailable_reason = fields[:reason].presence || "Not offered"
          end

          next if !row.changed? && !row.new_record?

          now = row.available? ? "#{row.hours}h" : row.unavailable_reason
          changes["price_#{key}"] = { "from" => was, "to" => now } unless was == now
          row.save!
        end

        changes.compact
      end

      # A failed save re-renders the form, and only the regions the admin
      # ticked exist as rows: build the rest so every tab is still on show.
      def fill_missing_regions
        ShopItemRegion.regions.each_key do |key|
          @item.shop_item_regions.build(region: key) if @item.region_row(key).nil?
        end
      end
    end
  end
end
