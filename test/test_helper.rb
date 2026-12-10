# Boots a throwaway in-memory Rails app for the tests. Run all with `bundle exec rake`.
ENV["RAILS_ENV"] = "test"
ENV["DATABASE_URL"] = "sqlite3::memory:"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "action_mailer/railtie"
require "active_job/railtie"
require "active_storage/engine"
require "action_text/engine"
require "action_cable/engine"
require "turbo-rails"
require "importmap-rails"
require "support_bot"

class Dummy < Rails::Application
  config.root = __dir__
  config.eager_load = false
  config.hosts.clear
  config.secret_key_base = "test"
  config.logger = Logger.new(nil)
  config.active_job.queue_adapter = :test
  config.action_mailer.delivery_method = :test
  config.active_storage.service = :test
  config.active_storage.service_configurations = {test: {service: "Disk", root: Dir.tmpdir}}
  config.action_cable.cable = {"adapter" => "test"}
end

# Appended so Active Storage's routes (direct uploads for rich text) stay drawn
Rails.application.routes.append do
  mount SupportBot::Engine, at: "/help"
  get "/faq", to: ->(_env) { [200, {}, ["faq"]] }, as: :faq
  root to: ->(_env) { [200, {}, ["home"]] }
end
Rails.application.initialize!

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:users) do |t|
    t.string :name
    t.string :email
  end
  create_table(:accounts) { |t| t.string :name }
  create_table :action_text_rich_texts do |t|
    t.string :name, null: false
    t.text :body
    t.references :record, null: false, polymorphic: true
    t.timestamps
  end
end
require Gem.loaded_specs["activestorage"].full_gem_path + "/db/migrate/20170806125915_create_active_storage_tables"
CreateActiveStorageTables.migrate(:up)
Dir[File.expand_path("../db/migrate/*.rb", __dir__)].sort.each do |file|
  require file
  File.basename(file, ".rb").sub(/\A\d+_/, "").camelize.constantize.migrate(:up)
end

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
