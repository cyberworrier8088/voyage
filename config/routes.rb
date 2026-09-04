Rails.application.routes.draw do
  root "home#show"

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
  # Handshake opens in its own tab; the opener polls `status` and swaps in
  # `picker` once it succeeds.
  get "/hackatime/status", to: "hackatime_connections#status", as: :hackatime_status
  get "/hackatime/picker", to: "hackatime_connections#picker", as: :hackatime_picker

  # `:step` constrained to real steps so a typo 404s at the router.
  get "/onboarding/:step", to: "onboarding#show", as: :onboarding,
      constraints: { step: Regexp.union(Onboarding::STEPS) }
  patch "/onboarding/:step", to: "onboarding#update",
        constraints: { step: Regexp.union(Onboarding::STEPS) }
  # Separate actions: accept and finish are distinct steps, and a stranger
  # may do the first (which prompts sign-in) without the second.
  post "/onboarding/:step/accept", to: "onboarding#accept", as: :accept_onboarding,
       constraints: { step: Onboarding::LAST_STEP }
  post "/onboarding/:step/finish", to: "onboarding#finish", as: :finish_onboarding,
       constraints: { step: Onboarding::LAST_STEP }

  # Constrained to Usernames::SEGMENT so a malformed name 404s at the router.
  # `u` is itself a reserved username (Usernames::SITE), so this can't be shadowed.
  get "/u/:username", to: "profiles#show", as: :profile,
      constraints: { username: Usernames::SEGMENT }

  resources :profile_comments, only: %i[create destroy], path: "u/:username/notes"

  # Public project page under the owner's namespace, so the URL names whose
  # work it is and the opted-out-profile 404 rule carries over.
  get "/u/:username/p/:id", to: "public_projects#show", as: :public_project,
      constraints: { username: Usernames::SEGMENT }
  resources :project_comments, only: %i[create destroy], path: "u/:username/p/:project_id/comments"

  resources :follows, only: %i[create destroy]

  # Start and switch are the same POST. Claim/decline settle the merch reward
  # after completion.
  resources :campaign_enrollments, only: :create do
    member do
      post :claim_reward
      post :decline_reward
    end
  end

  # format: false keeps `.png` literal in the path — some unfurlers decide
  # by extension, and Rails would otherwise treat it as a format.
  get "/u/:username/card.png", to: "share_cards#show", as: :profile_card,
      constraints: { username: Usernames::SEGMENT }, format: false

  # Own page (not a profile panel), since this setting can hide that page.
  resource :profile_settings, only: [ :show, :update ], path: "profile"

  resource :shop, only: :show, controller: "shop"
  resources :shop_items, only: :show, path: "shop/items"
  resources :shop_orders, only: [ :create ], path: "shop/orders"

  resource :inventory, only: :show, controller: "inventory"
  resource :leaderboard, only: :show, controller: "leaderboard"

  # The map itself lives on /home; /map keeps working for old links.
  get "/map", to: redirect("/home")
  resources :map_regions, only: [ :show ], param: :id, path: "map"

  resource :tour, only: :create
  # Not a page anybody visits directly — renders into a turbo frame so the
  # walkthrough can redraw it after paying out.
  resource :quest_board, only: :show, controller: "quests"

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
    resources :devlogs, only: [ :create ]
  end

  # Token is optional in the path because Joe's webhook sends only a URL;
  # WebhookTokenInPath lifts it into a header before the path is logged.
  post "webhooks/fraud/outcome(/:token)", to: "webhooks/fraud#outcome", as: :fraud_webhook

  # Own namespace, not a corner of /admin — a reviewer isn't an admin.
  namespace :review do
    root "projects#index"
    resources :projects, only: [ :index, :show ] do
      resources :comments, only: [ :create ]
      resource :flag, only: [ :create, :destroy ]
      resource :decision, only: [ :create ]
      # `undo` reverts the most recent answer; Devlog#undoable? gates it.
      resources :devlogs, only: [ :update ] do
        member { delete :undo }
      end
    end
    # Admin-only second pass over exported rounds; see Review::UnifiedReviewsController.
    resources :unified_reviews, only: [ :index, :show ] do
      member do
        post :submit
        post :revert
        post :return_review
        post :message
      end
    end
    # The reviewer resolving a returned review with a corrected justification.
    resources :returns, only: [ :update ]
  end

  # Own namespace, not a corner of /admin — the fulfiller role can open this
  # and nothing else on the staff side.
  namespace :fulfilment do
    root "orders#index"
    resources :orders, only: %i[show update] do
      member do
        post :fulfil
        post :refund
      end
    end
  end

  namespace :admin do
    root "dashboard#show"
    get "palette" => "palette#show"
    resources :campaigns do
      member do
        post :publish
        post :unpublish
      end
    end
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
    # `destroy` soft-deletes; see Project#delete_by!.
    resources :projects, only: [ :index, :show, :edit, :update, :destroy ] do
      member { post :restore }
    end
    # `destroy` soft-deletes; see ErrorReport.
    resources :error_reports, only: [ :index, :destroy ] do
      collection { delete :destroy_all }
    end

    namespace :shop do
      resources :items do
        member do
          post :sale
          patch :end_sale
        end
        resources :versions, only: :index
      end
      resources :orders, only: %i[index update] do
        member do
          post :fulfil
          post :refund
        end
      end
    end

    get "config", to: "config#show"
  end

  # Excluded from the route table entirely in prod, not just runtime-refused,
  # since this is destructive.
  if Rails.env.development?
    post "/dev/reset", to: "dev/database#reset", as: :dev_reset
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
