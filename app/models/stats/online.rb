# frozen_string_literal: true

module Stats
  # Members with a visible tab open: how many at once, when, and on which pages. Times are UTC.
  class Online
    PAGES_SHOWN = 15

    def self.call(filter) = Stats.fetch(:online, filter) { new(filter).to_h }

    def self.now(filter)
      PageActivity.where(user_id: filter.users.select(:id), bucket_at: PageActivity::BUCKET.ago..)
                  .distinct.count(:user_id)
    end

    def initialize(filter)
      @filter = filter
    end

    def to_h
      { hourly: hourly, by_hour_of_day: by_hour_of_day, pages: pages }
    end

    private

    attr_reader :filter

    def starts_at = [ filter.window.begin, PageActivity::KEEP_FOR.ago.beginning_of_hour ].max

    def ends_at = [ Time.current, filter.window.end ].min.beginning_of_hour

    def activity
      PageActivity.where(user_id: filter.users.select(:id), bucket_at: starts_at..filter.window.end)
    end

    # The most members online in any 5-minute bucket of each hour.
    def peaks
      @peaks ||= begin
        per_bucket = activity.group(:bucket_at).select("bucket_at, COUNT(DISTINCT user_id) AS online")
        PageActivity.from(per_bucket, :buckets)
                    .group(Arel.sql("date_trunc('hour', buckets.bucket_at)"))
                    .maximum("buckets.online")
                    .transform_keys { |hour| hour.utc }
      end
    end

    def hours
      @hours ||= (starts_at.beginning_of_hour.to_i..ends_at.to_i).step(1.hour.to_i).map { |t| Time.at(t).utc }
    end

    def hourly = hours.map { |hour| { at: hour, online: peaks.fetch(hour, 0) } }

    def by_hour_of_day
      hourly.group_by { |row| row[:at].hour }.sort.map do |hour, rows|
        { hour: hour, online: (rows.sum { |row| row[:online] }.to_f / rows.size).round(2) }
      end
    end

    def pages
      seconds = activity.group(:page).order(Arel.sql("SUM(seconds) DESC")).limit(PAGES_SHOWN).sum(:seconds)
      members = activity.where(page: seconds.keys).group(:page).distinct.count(:user_id)
      seconds.map { |page, total| { page: page, seconds: total, members: members.fetch(page, 0) } }
    end
  end
end
