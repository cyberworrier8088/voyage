# frozen_string_literal: true

# One page of a relation, and what a pager needs to draw itself.
#
# It stands in for the relation everywhere a view already iterated one, so
# putting a list on pages is a controller line and a `render Ui::PagerComponent`
# underneath it, not a rewrite of the table above.
class Paged
  include Enumerable

  DEFAULT_PER = 25

  attr_reader :page, :pages, :per, :total, :param

  # `param:` is the query parameter this list reads its page from. A page
  # holding more than one list gives each its own, so paging one leaves the
  # others where the reader left them.
  def initialize(scope, page:, per: DEFAULT_PER, param: :page)
    @per = per
    @param = param
    @total = count(scope)
    @pages = [ (@total.to_f / @per).ceil, 1 ].max
    # Clamped rather than 404: ?page=900 on a list that has shrunk is a stale
    # link, and the last page is the honest answer to it.
    @page = page.to_i.clamp(1, @pages)
    @records = scope.offset((@page - 1) * @per).limit(@per).to_a
  end

  def each(&) = @records.each(&)

  # This page's rows. The whole list's count is `total`.
  def size = @records.size

  # Whether the list holds anything at all, not whether this page does: a panel
  # that hid itself on an emptied page would take its own pager with it, and the
  # reader would have no way back.
  def any? = @total.positive?
  def empty? = @total.zero?

  def first_page? = @page == 1
  def last_page? = @page >= @pages
  def paged? = @pages > 1

  private

  # `except(:select)` because counting a relation that selects an expression
  # wraps the whole select list in COUNT(), and `COUNT(users.*, COUNT(...) AS
  # projects_count)` is not SQL. `except(:order)` because the ordering answers
  # nothing a count asks.
  #
  # A grouped relation then counts once per group, handing back a hash with an
  # entry for every row rather than a number.
  def count(scope)
    counted = scope.except(:select, :order).count
    counted.is_a?(Hash) ? counted.size : counted
  end
end
