# frozen_string_literal: true

Rails.application.routes.draw do
  get 'up' => 'rails/health#show', as: :rails_health_check

  resources :sites, only: [] do
    resources :subscriptions, only: :create
  end

  # The token goes in the query string, which is filtered in logs; paths are not.
  get 'confirm' => 'confirmations#show', as: :confirmation
  post 'confirm' => 'confirmations#create'
  get 'unsubscribe' => 'unsubscribes#show', as: :unsubscribe
  post 'unsubscribe' => 'unsubscribes#create'

  namespace :admin do
    root 'sites#index'
    resource :setup, only: %i[new create]
    resource :session, only: %i[new create destroy]
    resource :account, only: %i[edit update]
    resource :sending_account, path: 'sending' do
      post :send_test
    end
    resource :google_connection, path: 'sending/google', only: :create do
      get :callback
    end
    resources :sites, except: :destroy do
      post :check, on: :member
      resources :subscribers, only: %i[index destroy]
    end
  end
end
