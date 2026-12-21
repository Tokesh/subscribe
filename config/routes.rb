# frozen_string_literal: true

Rails.application.routes.draw do
  get 'up' => 'rails/health#show', as: :rails_health_check

  resources :sites, only: [] do
    resources :subscriptions, only: :create
  end

  get 'confirm/:token' => 'confirmations#show', as: :confirmation
  post 'confirm/:token' => 'confirmations#create'
  get 'unsubscribe/:token' => 'unsubscribes#show', as: :unsubscribe
  post 'unsubscribe/:token' => 'unsubscribes#create'

  namespace :admin do
    root 'sites#index'
    resources :sites, except: :destroy do
      post :check, on: :member
      resources :subscribers, only: %i[index destroy]
    end
  end
end
