# frozen_string_literal: true

# Strict CSP: no unsafe-inline anywhere. Exceptions, each earned:
#   - img_src/media_src `data:` — Tailwind's inline SVG glyphs and audio.
#   - img_src `blob:` — share card, fetched then handed to the browser as an
#     object URL by share_controller.js.
#   - form_action names the OmniAuth providers — browsers disagree on whether
#     form-action follows the sign-in redirect, so naming them avoids a
#     browser-specific breakage.
#   - style_src_attr :unsafe_inline — a nonce can't attach to an attribute,
#     and Turbo/JS position elements via inline `style`. Doesn't weaken
#     style-src on <style> elements/stylesheets, and can't run script.
#   - frame_ancestors :self (not :none) — test/system/mobile_test.rb frames
#     the app in itself to simulate a narrow viewport.
Rails.application.configure do
  auth_hosts = [
    Rails.application.config.hack_club_auth.base_url,
    Rails.application.config.hackatime.base_url
  ].compact_blank

  config.content_security_policy do |policy|
    policy.default_src      :self
    policy.script_src       :self
    policy.style_src        :self
    policy.style_src_attr   :unsafe_inline
    policy.img_src          :self, :data, :blob
    policy.font_src         :self
    policy.media_src        :self, :data
    policy.connect_src      :self
    policy.form_action      :self, *auth_hosts
    policy.frame_ancestors  :self
    policy.base_uri         :self
    policy.object_src       :none
  end

  # Nonce is per-response, not per-session: the session id is nil for
  # signed-out visitors, which would produce an empty nonce and block the
  # importmap script tag entirely. No whole-page caching, so nothing needs a
  # stable nonce across requests.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]

  # Set CSP_REPORT_ONLY=1 to watch the console instead of breaking a page.
  config.content_security_policy_report_only = ENV["CSP_REPORT_ONLY"].present?
end
