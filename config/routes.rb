Rails.application.routes.draw do
  root "home#show"

  # OmniAuth request phase is POST-only (see config/initializers/omniauth.rb),
  # so these are button_to targets, not links.
  post "/auth/:provider", to: "sessions#passthru", as: :auth_request,
       constraints: { provider: /hack_club|hackatime/ }
  match "/auth/hack_club/callback", to: "sessions#create", via: [ :get, :post ]
  match "/auth/hackatime/callback", to: "hackatime_connections#create", via: [ :get, :post ]
  match "/auth/failure", to: "sessions#failure", via: [ :get, :post ]
  delete "/sign_out", to: "sessions#destroy", as: :sign_out
  delete "/hackatime", to: "hackatime_connections#destroy", as: :hackatime_connection

  resources :projects do
    post :refresh, on: :member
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

  get "up" => "rails/health#show", as: :rails_health_check
end
