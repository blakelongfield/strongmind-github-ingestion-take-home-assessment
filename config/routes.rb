Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      resources :push_events, only: [:index, :show]
    end
  end

  get "/health", to: proc { [200, {}, ["ok"]] }
end
