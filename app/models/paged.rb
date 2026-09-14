# frozen_string_literal: true

class Paged
  include Enumerable

  DEFAULT_PER = 25

  attr_reader :page, :pages, :per, :total, :param

  def initialize(scope, page:, per: DEFAULT_PER, param: :page)
    @per = per
    @param = param
    @total = count(scope)
    @pages = [ (@total.to_f / @per).ceil, 1 ].max
    @page = page.to_i.clamp(1, @pages)
    @records = scope.offset((@page - 1) * @per).limit(@per).to_a
  end

  def each(&) = @records.each(&)

  def size = @records.size

  def any? = @total.positive?
  def empty? = @total.zero?

  def first_page? = @page == 1
  def last_page? = @page >= @pages
  def paged? = @pages > 1

  private

  # except(:select, :order): selecting an expression breaks COUNT(), and a grouped scope returns a hash, so that is collapsed to its size.
  def count(scope)
    counted = scope.except(:select, :order).count
    counted.is_a?(Hash) ? counted.size : counted
  end
end
