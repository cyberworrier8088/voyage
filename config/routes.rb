Rails.application.routes.draw do
  root "home#show"

  # The overworld, at an address of its own. It used to share `/` with the front
  # gate — one action rendering whichever of two unrelated screens `signed_in?`
  # said to — which meant the app's home screen could not be linked to, could
  # not be bookmarked as itself, and could not be told apart from the gate in a
  # log or a redirect. `/` is still the gate; anybody with a session is sent
  # here from it.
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

  # The way in. `:step` is constrained to the three real steps so a typo is a
  # 404 from the router rather than a controller branch, and `roll` is a POST
  # because it writes.
  get "/onboarding/:step", to: "onboarding#show", as: :onboarding,
      constraints: { step: Regexp.union(Onboarding::STEPS) }
  patch "/onboarding/:step", to: "onboarding#update",
        constraints: { step: Regexp.union(Onboarding::STEPS) }
  post "/onboarding/:step/roll", to: "onboarding#roll", as: :roll_onboarding,
       constraints: { step: Regexp.union(Onboarding::STEPS) }
  # The last step's two writes: `quest` takes the work and makes the draft,
  # `finish` closes the scene once Aldren has answered it. Two actions because
  # there is a beat of conversation between them, and somebody who shuts the tab
  # in the middle should come back to the reply rather than to the rest of the
  # app. Constrained to the one step they belong to, so the controller does not
  # have to ask.
  post "/onboarding/:step/quest", to: "onboarding#quest", as: :quest_onboarding,
       constraints: { step: Onboarding::LAST_STEP }
  post "/onboarding/:step/finish", to: "onboarding#finish", as: :finish_onboarding,
       constraints: { step: Onboarding::LAST_STEP }

  # The three the overview's rail opens onto. Singular resources: there is one
  # inventory and it is yours, so there is no id to put in the path.
  #
  # Each is a real page with a real URL first and a modal second. The rail
  # loads them into a dialog over the map through a Turbo frame, and the
  # fullscreen control in that dialog is a plain link to the same address — so
  # expanding a panel *is* this route, rather than a second copy of it that can
  # drift.
  # `controller:` spelled out because a singular resource still pluralises the
  # controller it looks for, and "InventoriesController" is not a thing anybody
  # would go looking for.
  resource :inventory, only: :show, controller: "inventory"
  resource :skills, only: :show, controller: "skills"
  resource :leaderboard, only: :show, controller: "leaderboard"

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
    resources :projects, only: [ :index, :show, :edit, :update, :destroy ]
  end

  # Not drawn anywhere else. A destructive route that only refuses at runtime is
  # one bad conditional away from existing in production; this one is not in the
  # routing table at all, so there is nothing to get wrong.
  if Rails.env.development?
    post "/dev/reset", to: "dev/database#reset", as: :dev_reset
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
