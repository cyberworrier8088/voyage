# frozen_string_literal: true

# What the browser is allowed to load, and from where.
#
# The app is a good fit for a strict policy and was already written for one
# without meaning to be: no inline `<script>`, no `style="…"` attribute
# anywhere, every dependency pinned through the importmap and vendored into
# `vendor/javascript`, and the fonts in `app/assets/fonts`. So `:self` covers
# nearly everything, and there is no `unsafe-inline` in here at all.
#
# The exceptions, each earned:
#
#   - `img_src` takes `data:` for the inline SVG glyphs Tailwind emits in
#     `background-image`, and `blob:` for the share card, which
#     share_controller.js fetches and hands to the browser as an object URL.
#   - `media_src` takes `data:` for the same reason on the audio side.
#   - `form_action` names the two providers. A sign-in POST goes to this app
#     and is redirected out by the OmniAuth middleware, and browsers disagree
#     about whether form-action follows a redirect. Naming them costs nothing
#     and the alternative is a policy that breaks sign-in in one browser.
#   - `style_src_attr` allows inline `style` attributes, which is the one
#     concession in here. It is not a choice: a nonce cannot be attached to an
#     attribute, `style-src` covers attributes as well as elements, and Turbo
#     sets one on its progress bar. Without it Firefox blocks that write and
#     anything else in the app that positions an element from JavaScript — the
#     ship sequence and the stage both stop halfway. A style attribute cannot
#     run script, and `style_src` still holds the line on `<style>` elements
#     and stylesheets, which is where an injection would want to go.
#
# `object_src :none` and `base_uri :self` are the two that turn a stray
# injection into a dead end rather than a script. `frame_ancestors :self` rather
# than `:none`: cross-origin framing is the one that matters, and clickjacking
# by a page that is already this app is not a threat — while test/system/
# mobile_test.rb renders every screen inside an iframe of this same app, which
# is how a browser that will not go below 500px wide is made to be a phone.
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

  # The importmap and the module script that starts the app are inline, and are
  # the only inline scripts in the app. `javascript_importmap_tags` stamps them
  # with this nonce, so `script_src :self` can stay free of `unsafe-inline`.
  #
  # Fresh per response rather than the session id the generated comment
  # suggests: the home page is served to visitors who have no session yet, and
  # there the session id is nil, which would put an empty nonce in the header
  # and an empty nonce on the tag, and no script would run at all. Nothing here
  # caches whole HTML responses, so there is no cached page for a per-response
  # nonce to fall out of step with.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]

  # Enforced. The app has no inline script or style to grandfather in, so there
  # is nothing to ease in gradually. CSP_REPORT_ONLY=1 is the way to watch the
  # console instead of breaking a page, if a later dependency needs the room.
  config.content_security_policy_report_only = ENV["CSP_REPORT_ONLY"].present?
end
