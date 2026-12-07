SupportBot::Engine.routes.draw do
  resources :tickets, only: [:index, :show, :new, :create, :update] do
    resources :messages, only: :create
  end
  get "/", to: "tickets#index" # unnamed, so a host layout's root_path stays the host's
end
