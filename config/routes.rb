Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      resources :imports, only: [:index, :show, :create, :destroy] do
        collection do
          post :preview
        end
      end
      
      # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
      # Can be used by load balancers and uptime monitors to verify that the app is live.
      get "up" => "rails/health#show", as: :rails_health_check
    end
  end
end
