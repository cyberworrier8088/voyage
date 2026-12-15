# Pin npm packages by running ./bin/importmap

pin "application"
# Pinned here, not under controllers/, so pin_all_from doesn't register these
# shared (non-Stimulus-controller) modules as controllers.
pin "settings"
pin "still_frames"
pin "impact"
pin "sparks"
pin "sound"
pin "island_engine", preload: false
pin "fishing_reel", preload: false
pin_all_from "app/javascript/arcade", under: "arcade", preload: false
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
# Controllers load when their data-controller first appears (controllers/index.js), so none are preloaded.
pin_all_from "app/javascript/controllers", under: "controllers", preload: false
pin "@rails/actioncable", to: "actioncable.esm.js", preload: false
pin "cable", preload: false
pin "sortablejs", preload: false # @1.15.7
pin "perfect-cursors", preload: false # @1.0.5
