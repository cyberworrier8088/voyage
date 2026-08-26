Rails.application.routes.draw do
  root "home#show"

  # `/` is the gate; anybody with a session is sent here from it.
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
  # The handshake opens in a tab of its own, so the page that asked polls
  # `status` and swaps in `picker` once the answer is yes.
  get "/hackatime/status", to: "hackatime_connections#status", as: :hackatime_status
  get "/hackatime/picker", to: "hackatime_connections#picker", as: :hackatime_picker

  # `:step` is constrained to the real steps, so a typo is a 404 from the
  # router rather than a controller branch.
  get "/onboarding/:step", to: "onboarding#show", as: :onboarding,
      constraints: { step: Regexp.union(Onboarding::STEPS) }
  patch "/onboarding/:step", to: "onboarding#update",
        constraints: { step: Regexp.union(Onboarding::STEPS) }
  post "/onboarding/:step/roll", to: "onboarding#roll", as: :roll_onboarding,
       constraints: { step: Regexp.union(Onboarding::STEPS) }
  # Two actions because there is a beat of conversation between them, and a
  # stranger may do the first and not the second: accepting is what puts the
  # sign-in in front of them.
  post "/onboarding/:step/accept", to: "onboarding#accept", as: :accept_onboarding,
       constraints: { step: Onboarding::LAST_STEP }
  post "/onboarding/:step/finish", to: "onboarding#finish", as: :finish_onboarding,
       constraints: { step: Onboarding::LAST_STEP }

  # The one public page. Short and at the root, because this is the address
  # people paste into a chat. The constraint is the username alphabet, so a
  # malformed name is a 404 from the router. `u` itself is a reserved username
  # (see Usernames::SITE), so this segment cannot be shadowed.
  get "/u/:username", to: "profiles#show", as: :profile,
      constraints: { username: Usernames::SEGMENT }

  # Writing on somebody's page and taking one back off it. Both are behind the
  # ordinary sign-in gate, so a stranger reads the page and nothing else.
  resources :profile_comments, only: %i[create destroy], path: "u/:username/notes"

  # `format: false` keeps the `.png` a literal part of the path: some unfurlers
  # decide whether a URL is an image by the extension, and Rails would
  # otherwise eat it as a format.
  get "/u/:username/card.png", to: "share_cards#show", as: :profile_card,
      constraints: { username: Usernames::SEGMENT }, format: false

  # A page of its own rather than a panel on the profile, because the switch
  # here can hide that page. Named `profile_settings` so the public route above
  # keeps the readable helper.
  resource :profile_settings, only: [ :show, :update ], path: "profile"

  # The shop. One page: the book of items above, the shopkeeper below. The
  # item's own page is the till: it shows the price in the chosen region and
  # asks for the confirmation before anything is spent.
  resource :shop, only: :show, controller: "shop"
  resources :shop_items, only: :show, path: "shop/items"
  resources :shop_orders, only: [ :create ], path: "shop/orders"

  resource :inventory, only: :show, controller: "inventory"
  resource :leaderboard, only: :show, controller: "leaderboard"

  # The walkthrough marking itself finished. The tour is drawn by the page.
  resource :tour, only: :create
  # The quest board on its own, so the walkthrough can redraw it after paying
  # for itself. Not a page anybody visits: it answers into a turbo frame.
  resource :quest_board, only: :show, controller: "quests"

  # No index and no show: a badge has no page of its own, only a tile to pin.
  resources :badges, only: [] do
    member do
      post :pin
      delete :unpin
    end
  end

  resources :projects do
    member do
      post :refresh
      post :ship
    end
    # Posting one only. A devlog is a note somebody wrote at a moment, so there
    # is nothing to edit and nothing to take back: the reviewer's answer to it
    # is the only thing that changes after it lands.
    resources :devlogs, only: [ :create ]
  end

  # Joe's outcome webhook. The token is optional in the path because Joe sends a
  # URL and nothing else, and WebhookTokenInPath lifts it into a header before
  # the path is logged. The segment stays in the route so the path helper still
  # builds the URL Joe is configured with.
  post "webhooks/fraud/outcome(/:token)", to: "webhooks/fraud#outcome", as: :fraud_webhook

  # Its own namespace rather than a corner of /admin: a reviewer is not an
  # admin, and hanging it off /admin would mean every gate there growing an
  # exception.
  namespace :review do
    root "projects#index"
    resources :projects, only: [ :index, :show ] do
      resources :comments, only: [ :create ]
      resource :flag, only: [ :create, :destroy ]
      resource :decision, only: [ :create ]
      # One action for both answers, for the same reason the verdict on a
      # submission is one: they are one form differing only in what they have
      # to say.
      # `undo` takes back the most recent answer, for the reviewer who pressed
      # the wrong key. Devlog#undoable? decides when it is allowed.
      resources :devlogs, only: [ :update ] do
        member { delete :undo }
      end
    end
  end

  # The fulfilment dashboard: every order, and one page per order with
  # everything the person posting it needs. Its own namespace rather than a
  # corner of /admin, because the fulfiller role can open this and nothing
  # else on the staff side.
  namespace :fulfilment do
    root "orders#index"
    # `update` is the internal note, same as the admin queue.
    resources :orders, only: %i[show update] do
      member do
        post :fulfil
        post :refund
      end
    end
  end

  namespace :admin do
    root "dashboard#show"
    resource :settings, only: [ :update ] do
      post :lock
      post :unlock
    end
    resources :users, only: [ :index, :show, :edit, :update ] do
      member do
        post :suspend
        post :unsuspend
      end
    end
    # `destroy` takes a submission down without removing it. See
    # Project#delete_by!.
    resources :projects, only: [ :index, :show, :edit, :update, :destroy ] do
      member { post :restore }
    end
    # `destroy` puts one away rather than deleting it. See ErrorReport.
    resources :error_reports, only: [ :index, :destroy ] do
      collection { delete :destroy_all }
    end

    # The shop's back office: the catalogue and the orders queue. Sales are
    # created and ended from the item's own page, where they take effect.
    namespace :shop do
      resources :items do
        member do
          post :sale
          patch :end_sale
        end
        resources :versions, only: :index
      end
      # `update` is the internal note on an order, which the queue saves inline.
      resources :orders, only: %i[index update] do
        member do
          post :fulfil
          post :refund
        end
      end
    end

    get "config", to: "config#show"
  end

  # A destructive route that only refuses at runtime is one bad conditional
  # away from existing in production, so this one is not in the table at all.
  if Rails.env.development?
    post "/dev/reset", to: "dev/database#reset", as: :dev_reset
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
