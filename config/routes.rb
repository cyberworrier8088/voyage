Rails.application.routes.draw do
  root "home#show"

  # The overworld, at an address of its own so it can be linked, bookmarked and
  # told apart from the gate in a log. `/` is still the gate; anybody with a
  # session is sent here from it.
  get "/home", to: "home#overview", as: :overview

  # OmniAuth request phase is POST-only (see config/initializers/omniauth.rb),
  # so these are button_to targets, not links.
  post "/auth/:provider", to: "sessions#passthru", as: :auth_request,
       constraints: { provider: /hack_club|hackatime/ }
  match "/auth/hack_club/callback", to: "sessions#create", via: [ :get, :post ]
  match "/auth/hackatime/callback", to: "hackatime_connections#create", via: [ :get, :post ]
  match "/auth/failure", to: "sessions#failure", via: [ :get, :post ]
  delete "/sign_out", to: "sessions#destroy", as: :sign_out
  delete "/hackatime", to: "hackatime_connections#destroy", as: :hackatime_connection
  # The handshake opens in a tab of its own, so the page that asked for it has
  # to find out on its own that it worked. `status` is what it asks, and
  # `picker` is the list it swaps in once the answer is yes.
  get "/hackatime/status", to: "hackatime_connections#status", as: :hackatime_status
  get "/hackatime/picker", to: "hackatime_connections#picker", as: :hackatime_picker

  # The way in. `:step` is constrained to the real steps so a typo is a 404
  # from the router rather than a controller branch, and `roll` is a POST
  # because it writes.
  get "/onboarding/:step", to: "onboarding#show", as: :onboarding,
      constraints: { step: Regexp.union(Onboarding::STEPS) }
  patch "/onboarding/:step", to: "onboarding#update",
        constraints: { step: Regexp.union(Onboarding::STEPS) }
  post "/onboarding/:step/roll", to: "onboarding#roll", as: :roll_onboarding,
       constraints: { step: Regexp.union(Onboarding::STEPS) }
  # The last step's two writes: `accept` takes the quest, `finish` closes the
  # scene. Two actions because there is a beat of conversation between them,
  # and because a stranger may do the first and not the second: accepting is
  # what puts the sign-in in front of them. Constrained to the one step they
  # belong to, so the controller does not have to ask.
  post "/onboarding/:step/accept", to: "onboarding#accept", as: :accept_onboarding,
       constraints: { step: Onboarding::LAST_STEP }
  post "/onboarding/:step/finish", to: "onboarding#finish", as: :finish_onboarding,
       constraints: { step: Onboarding::LAST_STEP }

  # The three the overview's rail opens onto. Singular resources: there is one
  # inventory and it is yours, so there is no id to put in the path.
  #
  # Each is an ordinary page at its own address. The rail's keys are plain
  # links (there is no dialog and no Turbo frame) so a room you can be *in*
  # has a URL you can send somebody and a back button that means what it says.
  # `controller:` spelled out because a singular resource still pluralises the
  # controller it looks for, and "InventoriesController" is not a thing anybody
  # would go looking for.
  # The one public page in the app. Short and at the root rather than under
  # /users/, because this is the address people paste into a chat.
  #
  # The constraint is the username alphabet, so a request for /u/what%20is%20this
  # is a 404 from the router rather than a controller lookup. `u` itself is a
  # reserved username (see Usernames::SITE), so this segment can never be
  # shadowed by somebody's page.
  get "/u/:username", to: "profiles#show", as: :profile,
      constraints: { username: Usernames::SEGMENT }

  # The picture a chat client draws for the page above. `format: false` so the
  # `.png` stays a literal part of the path: it is there because some unfurlers
  # decide whether a URL is an image by looking at the extension, and Rails
  # would otherwise eat it as a format and hand back an address with nothing on
  # the end.
  get "/u/:username/card.png", to: "share_cards#show", as: :profile_card,
      constraints: { username: Usernames::SEGMENT }, format: false

  # The one decision somebody makes about their own page: whether it exists.
  # A page of its own rather than a panel on the profile, because a switch that
  # hides the page it is drawn on is a switch you have to flip to find out where
  # it went. Named `profile_settings` rather than `profile` so the public route
  # above keeps the readable helper.
  resource :profile_settings, only: [ :show, :update ], path: "profile"

  resource :inventory, only: :show, controller: "inventory"
  resource :coins, only: :show, controller: "coins"
  resource :leaderboard, only: :show, controller: "leaderboard"

  # The walkthrough on /home marking itself finished. Create only: there is
  # nothing to look at here, and the tour itself is drawn by the page.
  resource :tour, only: :create

  # Choosing which two or three to show off. No index and no show: a badge has
  # no page of its own, only a tile in the grid, so the only thing there is to
  # do to one is pin it.
  resources :badges, only: [] do
    member do
      post :pin
      delete :unpin
    end
  end

  resources :projects do
    member do
      post :refresh
      # Handing in, and handing in again after a rejection. Both are the same
      # act from the participant's side, so both are this one route.
      post :ship
    end
  end

  # The review panel. A namespace of its own rather than a corner of /admin,
  # because a reviewer is not an admin: this is the only staff area they can
  # reach, and hanging it off the admin namespace would mean every gate in
  # there growing an exception.
  namespace :review do
    root "projects#index"
    resources :projects, only: [ :index, :show ] do
      resources :comments, only: [ :create ]
      resource :decision, only: [ :create ]
    end
  end

  namespace :admin do
    root "dashboard#show"
    resource :settings, only: [ :update ] do
      post :lock
      post :unlock
    end
    resources :users, only: [ :index, :show, :edit, :update ]
    # `destroy` takes a submission down without removing it, so there has to be
    # a way back up. See Project#delete_by!.
    resources :projects, only: [ :index, :show, :edit, :update, :destroy ] do
      member { post :restore }
    end
  end

  # Not drawn anywhere else. A destructive route that only refuses at runtime is
  # one bad conditional away from existing in production; this one is not in the
  # routing table at all, so there is nothing to get wrong.
  if Rails.env.development?
    post "/dev/reset", to: "dev/database#reset", as: :dev_reset
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
