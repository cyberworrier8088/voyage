# frozen_string_literal: true

# A connection started from a button in the same tab returns to the page it started on.
# One opened in a new tab by the project form ends on a page that says to close the tab.
module ConnectionResult
  private

  def finish_connection(connected, message, reason: nil, status: :ok)
    if request.env["omniauth.params"]&.key?("back")
      return redirect_to(url_from(request.env["omniauth.origin"]) || overview_path,
                         connected ? { notice: message } : { alert: reason || message })
    end

    @connected = connected
    @reason = reason
    render :create, status: status
  end
end
