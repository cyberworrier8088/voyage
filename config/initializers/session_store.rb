# frozen_string_literal: true

# Same key Rails derives from `module V2`; renaming it signs every member out on deploy.
# Matches User::SESSION_LIFETIME, which can't be referenced while initializers load.
Rails.application.config.session_store :cookie_store, key: "_v2_session", expire_after: 30.days
