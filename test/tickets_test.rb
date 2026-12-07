# Runs against a throwaway in-memory Rails app: `bundle exec ruby -Itest test/tickets_test.rb`
ENV["RAILS_ENV"] = "test"
ENV["DATABASE_URL"] = "sqlite3::memory:"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "support"

class Dummy < Rails::Application
  config.root = __dir__
  config.eager_load = false
  config.hosts.clear
  config.secret_key_base = "test"
  config.logger = Logger.new(nil)
end

Rails.application.initialize!
Rails.application.routes.draw { mount Support::Engine, at: "/help" }

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:users) { |t| t.string :name }
  create_table(:accounts) { |t| t.string :name }
end
require_relative "../db/migrate/20261207000000_create_support_tickets"
CreateSupportTickets.migrate(:up)

class User < ActiveRecord::Base; end
class Account < ActiveRecord::Base; end

class Current < ActiveSupport::CurrentAttributes
  attribute :user, :tenant
end

# Stands in for a Devise host: current_user + authenticate_user!
class ApplicationController < ActionController::Base
  skip_forgery_protection
  def authenticate_user! = (head(:unauthorized) unless current_user)
  def current_user = User.find_by(id: request.headers["X-User"])
end

require "minitest/autorun"

class TicketsTest < ActionDispatch::IntegrationTest
  setup do
    Support::Ticket.delete_all
    @alice = User.create!(name: "alice")
    @bob = User.create!(name: "bob")
    @acme = Account.create!(name: "acme")
    @other = Account.create!(name: "other")
    Support.current_tenant = -> { Account.find_by(id: request.headers["X-Tenant"]) }
  end

  test "signed-out visitors are turned away so tickets never leak" do
    get "/help/tickets"
    assert_response :unauthorized
  end

  test "a new ticket is stamped with the current user and tenant" do
    post "/help/tickets", params: {ticket: {subject: "Login broken", body: "Help"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    ticket = Support::Ticket.last
    assert_equal [@alice, @acme, "open"], [ticket.user, ticket.tenant, ticket.status]
  end

  test "tenants only see their own tickets, including by direct id" do
    mine = Support::Ticket.create!(subject: "acme issue", body: "x", user: @alice, tenant: @acme)
    theirs = Support::Ticket.create!(subject: "other issue", body: "x", user: @bob, tenant: @other)
    headers = {"X-User" => @alice.id, "X-Tenant" => @acme.id}

    get "/help/tickets", headers: headers
    assert_includes response.body, mine.subject
    refute_includes response.body, theirs.subject

    get "/help/tickets/#{theirs.id}", headers: headers
    assert_response :not_found
  end

  test "without a tenant users only see their own tickets" do
    Support.current_tenant = -> {}
    Support::Ticket.create!(subject: "alice issue", body: "x", user: @alice)
    Support::Ticket.create!(subject: "bob issue", body: "x", user: @bob)

    get "/help/tickets", headers: {"X-User" => @alice.id}
    assert_includes response.body, "alice issue"
    refute_includes response.body, "bob issue"
  end

  test "a ticket can be closed" do
    ticket = Support::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    patch "/help/tickets/#{ticket.id}", params: {ticket: {status: "closed"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    assert ticket.reload.closed?
  end

  test "default current_user falls back to Current.user for Rails auth hosts" do
    rails_auth_controller = Object.new # no current_user method, like the Rails 8 generator
    Current.user = @bob
    assert_equal @bob, rails_auth_controller.instance_exec(&Support.current_user)
  ensure
    Current.reset
  end

  test "default authenticate calls require_authentication for Rails auth hosts" do
    called = false
    controller = Object.new
    controller.define_singleton_method(:require_authentication) { called = true }
    controller.singleton_class.send(:private, :require_authentication)
    controller.instance_exec(&Support.authenticate)
    assert called
  end
end
