# frozen_string_literal: true

class HealthController < Rails::HealthController
  def show
    return super if WarmUp.ready?

    render plain: "warming up", status: :service_unavailable
  end
end
