# frozen_string_literal: true

module Admin
  class StatsController < BaseController
    TABS = {
      "activity" => "Activity",
      "online" => "Online",
      "funnel" => "Funnel",
      "retention" => "Retention",
      "churn" => "Churn",
      "engagement" => "Engagement"
    }.freeze

    PARTIALS = {
      "activity" => "admin/stats/activity",
      "online" => "admin/stats/online",
      "funnel" => "admin/stats/funnel",
      "retention" => "admin/stats/retention",
      "churn" => "admin/stats/churn",
      "engagement" => "admin/stats/engagement"
    }.freeze

    def show
      @filter = Stats::Filter.new(range: params[:range], segment: params[:segment], source: params[:source],
                                  from: params[:from], to: params[:to])
      @tab = TABS.key?(params[:tab]) ? params[:tab] : "activity"

      case @tab
      when "activity" then @overview = Stats::Overview.call(@filter)
      when "online"
        @online = Stats::Online.call(@filter)
        @online_now = Stats::Online.now(@filter)
      when "funnel" then @funnel = Stats::Funnel.call(@filter)
      when "retention" then @retention = Stats::Retention.call(@filter)
      when "churn" then @churn = Stats::Churn.call(@filter)
      when "engagement" then @engagement = Stats::Engagement.call(@filter)
      end
    end
  end
end
