SupportBot::Engine.routes.draw do
  resources :tickets, only: [:index, :show, :new, :create, :update] do
    resources :messages, only: :create
  end
  root to: "tickets#index"
end
