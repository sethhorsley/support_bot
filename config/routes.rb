Support::Engine.routes.draw do
  resources :tickets, only: [:index, :show, :new, :create, :update]
  root to: "tickets#index"
end
