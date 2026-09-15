# Pin npm packages by running ./bin/importmap

pin "application"
# Pinned here, not under controllers/, so pin_all_from doesn't register these
# shared (non-Stimulus-controller) modules as controllers.
pin "settings"
pin "impact"
pin "sparks"
pin "sound"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin "@rails/actioncable", to: "actioncable.esm.js"
pin "cable"
