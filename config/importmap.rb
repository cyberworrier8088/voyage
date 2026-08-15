# Pin npm packages by running ./bin/importmap

pin "application"
# Shared by three controllers rather than owned by one of them, so it is pinned
# beside the entry point instead of living under controllers/ where
# `pin_all_from` would register it as one.
pin "settings"
# The three halves of a thing landing — the freeze and the shake, the shards,
# the chime. Pinned here for the same reason `settings` is: they are shared by
# `impact_controller` and by whatever celebrates next, and under `controllers/`
# `pin_all_from` would register each of them as a Stimulus controller.
pin "impact"
pin "sparks"
pin "sound"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
