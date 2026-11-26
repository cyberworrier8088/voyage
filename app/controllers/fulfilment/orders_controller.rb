# frozen_string_literal: true

module Fulfilment
  class OrdersController < ApplicationController
    before_action :require_fulfiller!
    before_action :set_order, except: %i[index export bulk_approve]
    before_action :refuse_own_order, except: %i[index export bulk_approve show]

    BULK_LIMIT = 100

    def index
      @orders = paginate(filtered_orders)
      @shop_items = ShopItem.order(:name)
      @filtered_user = User.find_by(id: params[:user_id]) if params[:user_id].present?
    end

    # Includes shipping addresses, so every download is logged.
    def export
      export = ShopOrderExport.new(filtered_orders)
      AdminAction.record(actor: current_user, target: current_user, action: "orders.exported",
                         changes: { "filters" => params.permit(*EXPORT_FILTERS).to_h.compact_blank })
      send_data export.to_csv, filename: export.filename, type: "text/csv"
    end

    def show
      @sources = @order.shop_item.shop_item_sources.select { |s| s.region == @order.region }
      @region_row = @order.shop_item.region_row(@order.region)
      @earlier_orders = @order.user.shop_orders.where(created_at: ...@order.created_at).count
      unless @order.fulfillable?
        @next_order = ShopOrder.where(status: %w[placed approved]).where.not(id: @order.id)
                               .order(:created_at, :id).first
      end
    end

    # admin_note is internal; the buyer never sees it.
    def update
      if @order.note!(params.expect(shop_order: [ :admin_note ])[:admin_note], actor: current_user)
        redirect_to fulfilment_order_path(@order), notice: "Note saved."
      else
        redirect_to fulfilment_order_path(@order),
                    alert: @order.errors.full_messages.to_sentence
      end
    end

    def fulfil
      note = params.expect(shop_order: [ :external_note ])[:external_note]

      if @order.fulfil!(actor: current_user, note: note)
        Notices.order_fulfilled(@order)
        Notification.record!(
          user: @order.user, kind: :delivery, subject: @order,
          title: "Your #{@order.item_name} was marked as fulfilled!",
          body: @order.external_note.presence,
          path: shop_order_path(@order)
        )
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: "Marked fulfilled."
      else
        redirect_to fulfilment_order_path(@order), alert: "Only a waiting or approved order can be fulfilled."
      end
    end

    def buyer_note
      note = params.expect(shop_order: [ :external_note ])[:external_note]
      changed = @order.external_note
      unless @order.buyer_note!(note, actor: current_user)
        alert = @order.errors.full_messages.to_sentence.presence || "Only a fulfilled order's note can be changed here."
        return redirect_to fulfilment_order_path(@order), alert: alert
      end

      if @order.external_note.present? && @order.external_note != changed
        Notification.record!(user: @order.user, actor: current_user, kind: :delivery, subject: @order,
                             title: "Update on your #{@order.item_name} order",
                             body: @order.external_note, path: shop_order_path(@order))
      end
      redirect_to fulfilment_order_path(@order), notice: "Note to the buyer saved."
    end

    def approve
      transition(@order.approve!(actor: current_user), "Approved.",
                 "Only a waiting or held order from a verified, unrestricted buyer can be approved.")
    end

    def bulk_approve
      ids = Array(params[:order_ids]).compact_blank.uniq.first(BULK_LIMIT)
      return redirect_back_or_to fulfilment_root_path, alert: "Tick at least one order." if ids.empty?

      orders = ShopOrder.where(id: ids).order(:id)
      orders = orders.where.not(user_id: current_user.id) unless current_user.super_admin?
      approved = orders.count do |order|
        order.approve!(actor: current_user).tap { |done| ShopTransactionJob.perform_later(order.id) if done }
      end
      skipped = ids.size - approved
      notice = "Approved #{approved} #{'order'.pluralize(approved)}."
      if skipped.positive?
        notice += " #{skipped} skipped: only waiting or held orders from verified, unrestricted buyers can be " \
                  "approved, and never your own."
      end
      redirect_back_or_to fulfilment_root_path, notice: notice
    end

    def hold
      reason = params[:reason].to_s.strip
      return redirect_to fulfilment_order_path(@order), alert: "Write down why you're holding it." if reason.empty?

      transition(@order.hold!(actor: current_user, reason: reason), "Put on hold.", "That order can't be put on hold.")
    end

    def release
      transition(@order.release!(actor: current_user), "Released from hold.", "Only a held order can be released.")
    end

    def reject
      note = params.expect(shop_order: [ :external_note ])[:external_note].to_s.strip
      return redirect_to fulfilment_order_path(@order), alert: "Write down why you're rejecting it." if note.empty?

      rejected = @order.reject!(actor: current_user, note: note)
      Notices.order_rejected(@order) if rejected
      transition(rejected, "Rejected. Coins and stock have been returned.", "That order is already closed.")
    end

    def refund
      note = params.expect(shop_order: [ :external_note ])[:external_note].to_s.strip
      return redirect_to fulfilment_order_path(@order), alert: "Write down why you're refunding it." if note.empty?

      if @order.refund!(actor: current_user, note: note, internal_reason: params[:internal_reason].to_s.strip.first(2_000))
        Notices.order_refunded(@order)
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: "Refunded. Coins have been restored to the user's balance."
      else
        redirect_to fulfilment_order_path(@order), alert: "That order is already closed."
      end
    end

    private

    EXPORT_FILTERS = %i[status region shop_item_id user_id q].freeze

    def filtered_orders
      orders = ShopOrder.includes(:user, :shop_item)
      orders =
        if params[:status].blank? then orders.where(status: %w[placed approved]).order(:created_at, :id)
        elsif params[:status].in?(ShopOrder.statuses.keys) then orders.where(status: params[:status]).newest_first
        else orders.newest_first
        end
      orders = orders.where(region: params[:region]) if params[:region].in?(ShopItemRegion::LABELS.keys)
      orders = orders.where(shop_item_id: params[:shop_item_id]) if params[:shop_item_id].present?
      orders = orders.where(user_id: params[:user_id]) if params[:user_id].present?
      return orders if params[:q].blank?

      orders.references(:user).where(
        "shop_orders.item_name ILIKE :t OR users.email ILIKE :t OR users.name ILIKE :t OR " \
        "users.username ILIKE :t OR users.slack_id ILIKE :t",
        t: search_term(params[:q])
      )
    end

    def transition(done, notice, alert)
      if done
        ShopTransactionJob.perform_later(@order.id)
        redirect_to fulfilment_order_path(@order), notice: notice
      else
        redirect_to fulfilment_order_path(@order), alert: alert
      end
    end

    # 404, not a redirect: a page you can't open is a page that isn't there.
    def require_fulfiller!
      return if current_user&.can_fulfil?

      raise ActionController::RoutingError, "Not Found"
    end

    def set_order
      @order = ShopOrder.includes(:user, shop_item: :shop_item_sources).find(params[:id])
    end

    def refuse_own_order
      return unless @order.user_id == current_user.id && !current_user.super_admin?

      redirect_to fulfilment_order_path(@order), alert: "Another fulfiller has to handle your own order."
    end
  end
end
