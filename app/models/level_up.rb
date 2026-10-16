# frozen_string_literal: true

# Level-ups are not stored: a user's level is a function of their lifetime coins, so each one is
# the ledger entry whose running balance first crossed a threshold.
class LevelUp
  Row = Data.define(:id, :user, :level, :at)

  THRESHOLDS = "ARRAY[#{Keep::LEVEL_THRESHOLDS.join(',')}]".freeze

  def self.recent(limit:, user: nil, users: User.all) = new(limit: limit, user: user, users: users).rows

  def initialize(limit:, user:, users:)
    @limit = limit
    @user = user
    @users = users
  end

  def rows
    plucked = crossings.limit(@limit).pluck("running.id", "running.user_id", "running.created_at", "running.balance")
    people = User.where(id: plucked.map(&:second)).index_by(&:id)
    plucked.map do |id, user_id, at, balance|
      Row.new(id: id, user: people.fetch(user_id), level: Keep.level_for(balance), at: at)
    end
  end

  private

  def running
    scope = LedgerEntry.where.not(coins: 0)
    scope = scope.where(user: @user) if @user
    scope.select("id, user_id, created_at, coins, SUM(coins) OVER (PARTITION BY user_id ORDER BY created_at, id) AS balance")
  end

  def crossings
    LedgerEntry.from(running, :running)
               .joins("INNER JOIN users ON users.id = running.user_id").merge(@users)
               .where("#{level_sql('running.balance')} > #{level_sql('running.balance - running.coins')}")
               .order("running.created_at DESC, running.id DESC")
  end

  def level_sql(balance) = "(SELECT COUNT(*) FROM unnest(#{THRESHOLDS}) AS threshold WHERE threshold <= #{balance})"
end
