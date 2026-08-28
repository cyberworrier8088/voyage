# frozen_string_literal: true

module Admin
  module Shop
    # Catalogue back office: region prices, sources, options and sales edited
    # from one form; every save records a version.
    class ItemsController < BaseController
      before_action :set_item, only: %i[show edit update destroy sale end_sale versions]

      # Whitelists for the filter/sort query params — a hand-typed `?sort=...`
      # value not in these hashes falls through to the default.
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
        # Blank rows for every region tab, plus one source/option, so a new
        # item form has something to fill in without JS-driven row adding.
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
        # Belt-and-suspenders: the association is restrict_with_error too, so
        # this only guards against a 500 on a crafted request.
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
        # NULL stock means unlimited, so it sorts to the end, not wherever
        # the database defaults NULLs to.
        when "stock" then items.order(Arel.sql("stock ASC NULLS LAST"), :name)
        when "cheapest" then by_price(items, descending: false)
        when "dearest" then by_price(items, descending: true)
        else items.order(:kind, :tier, :name)
        end
      end

      # Price isn't a column (hours * rate, sale-overridable, per-region), so
      # sorting it means replicating ShopItem's own pricing rules in SQL —
      # done here in Ruby instead, since the catalogue is small and preloaded.
      # An item with no price anywhere sorts to the bottom either direction.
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

      # Regions arrive as `regions[<key>]` with available/hours/reason. Returns
      # a diff of what changed, merged into the version trail by the caller.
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
              # A blank/nonsense hours value must not become a free-item offer.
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
