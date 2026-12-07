# Boots a throwaway in-memory Rails app for the tests. Run all with `bundle exec rake`.
ENV["RAILS_ENV"] = "test"
ENV["DATABASE_URL"] = "sqlite3::memory:"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "action_mailer/railtie"
require "active_job/railtie"
require "support_bot"

class Dummy < Rails::Application
  config.root = __dir__
  config.eager_load = false
  config.hosts.clear
  config.secret_key_base = "test"
  config.logger = Logger.new(nil)
  config.active_job.queue_adapter = :test
  config.action_mailer.delivery_method = :test
end

Rails.application.initialize!
Rails.application.routes.draw do
  mount SupportBot::Engine, at: "/help"
  get "/faq", to: ->(_env) { [200, {}, ["faq"]] }, as: :faq
  root to: ->(_env) { [200, {}, ["home"]] }
end

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:users) do |t|
    t.string :name
    t.string :email
  end
  create_table(:accounts) { |t| t.string :name }
end
require_relative "../db/migrate/20261207000000_create_support_bot_tickets"
require_relative "../db/migrate/20261207150000_create_support_bot_messages"
CreateSupportBotTickets.migrate(:up)
CreateSupportBotMessages.migrate(:up)

class User < ActiveRecord::Base; end
class Account < ActiveRecord::Base; end

class Current < ActiveSupport::CurrentAttributes
  attribute :user, :tenant
end

class ApplicationMailer < ActionMailer::Base
  default from: "help@example.com"
end

# Stands in for a Devise host: current_user + authenticate_user!
class ApplicationController < ActionController::Base
  skip_forgery_protection
  def authenticate_user! = (head(:unauthorized) unless current_user)
  def current_user = User.find_by(id: request.headers["X-User"])
end

require "minitest/autorun"
