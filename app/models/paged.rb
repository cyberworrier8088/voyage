# frozen_string_literal: true

# One page of a relation plus what Ui::PagerComponent needs to render itself.
class Paged
  include Enumerable

  DEFAULT_PER = 25

  attr_reader :page, :pages, :per, :total, :param

  # `param:` lets multiple paged lists on one page each track their own
  # position independently.
  def initialize(scope, page:, per: DEFAULT_PER, param: :page)
    @per = per
    @param = param
    @total = count(scope)
    @pages = [ (@total.to_f / @per).ceil, 1 ].max
    # Clamped, not 404'd: a stale ?page=900 link just lands on the last page.
    @page = page.to_i.clamp(1, @pages)
    @records = scope.offset((@page - 1) * @per).limit(@per).to_a
  end

  def each(&) = @records.each(&)

  # This page's row count. Use `total` for the whole list's.
  def size = @records.size

  # Whether the list has any rows at all, not whether this page does — used
  # to keep the pager visible on an emptied last page.
  def any? = @total.positive?
  def empty? = @total.zero?

  def first_page? = @page == 1
  def last_page? = @page >= @pages
  def paged? = @pages > 1

  private

  # `except(:select, :order)`: selecting an expression breaks COUNT(), and
  # order is irrelevant to a count. A grouped scope returns a hash (one entry
  # per group) rather than a number, so that's collapsed to its size.
  def count(scope)
    counted = scope.except(:select, :order).count
    counted.is_a?(Hash) ? counted.size : counted
  end
end
