# Runs against a throwaway in-memory Rails app: `bundle exec ruby -Itest test/tickets_test.rb`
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

class TicketsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    SupportBot::Message.delete_all
    SupportBot::Ticket.delete_all
    @alice = User.create!(name: "alice", email: "alice@example.com")
    @bob = User.create!(name: "bob", email: "bob@example.com")
    @acme = Account.create!(name: "acme")
    @other = Account.create!(name: "other")
    SupportBot.current_tenant = -> { Account.find_by(id: request.headers["X-Tenant"]) }
    SupportBot.staff = -> { request.headers["X-Staff"].present? }
    SupportBot.emails = -> { true }
  end

  test "signed-out visitors are turned away so tickets never leak" do
    get "/help/tickets"
    assert_response :unauthorized
  end

  test "a new ticket is stamped with the current user and tenant" do
    post "/help/tickets", params: {ticket: {subject: "Login broken", body: "Help"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    ticket = SupportBot::Ticket.last
    assert_equal [@alice, @acme, "open"], [ticket.user, ticket.tenant, ticket.status]
  end

  test "tenants only see their own tickets, including by direct id" do
    mine = SupportBot::Ticket.create!(subject: "acme issue", body: "x", user: @alice, tenant: @acme)
    theirs = SupportBot::Ticket.create!(subject: "other issue", body: "x", user: @bob, tenant: @other)
    headers = {"X-User" => @alice.id, "X-Tenant" => @acme.id}

    get "/help/tickets", headers: headers
    assert_includes response.body, mine.subject
    refute_includes response.body, theirs.subject

    get "/help/tickets/#{theirs.id}", headers: headers
    assert_response :not_found
  end

  test "without a tenant users only see their own tickets" do
    SupportBot.current_tenant = -> {}
    SupportBot::Ticket.create!(subject: "alice issue", body: "x", user: @alice)
    SupportBot::Ticket.create!(subject: "bob issue", body: "x", user: @bob)

    get "/help/tickets", headers: {"X-User" => @alice.id}
    assert_includes response.body, "alice issue"
    refute_includes response.body, "bob issue"
  end

  test "a ticket can be closed" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    patch "/help/tickets/#{ticket.id}", params: {ticket: {status: "closed"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    assert ticket.reload.closed?
  end

  test "replies build a thread on the ticket, attributed to whoever wrote them" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "Any update?"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "Fixed now"}}, headers: {"X-User" => @bob.id, "X-Tenant" => @acme.id, "X-Staff" => "1"}

    assert_equal [["Any update?", @alice], ["Fixed now", @bob]], ticket.messages.map { [it.body, it.user] }
    get "/help/tickets/#{ticket.id}", headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    assert_operator response.body.index("Any update?"), :<, response.body.index("Fixed now")
  end

  test "customers in the same tenant cannot see each other's tickets" do
    SupportBot::Ticket.create!(subject: "alice issue", body: "x", user: @alice, tenant: @acme)
    bobs = SupportBot::Ticket.create!(subject: "bob issue", body: "x", user: @bob, tenant: @acme)
    headers = {"X-User" => @alice.id, "X-Tenant" => @acme.id}

    get "/help/tickets", headers: headers
    assert_includes response.body, "alice issue"
    refute_includes response.body, "bob issue"

    get "/help/tickets/#{bobs.id}", headers: headers
    assert_response :not_found
  end

  test "staff see every ticket in their tenant with who opened it, but not other tenants" do
    SupportBot::Ticket.create!(subject: "alice issue", body: "x", user: @alice, tenant: @acme)
    SupportBot::Ticket.create!(subject: "other issue", body: "x", user: @alice, tenant: @other)

    get "/help/tickets", headers: {"X-User" => @bob.id, "X-Tenant" => @acme.id, "X-Staff" => "1"}
    assert_includes response.body, "alice issue"
    assert_includes response.body, "alice"
    refute_includes response.body, "other issue"
  end

  test "users cannot reply to another tenant's ticket" do
    theirs = SupportBot::Ticket.create!(subject: "s", body: "b", user: @bob, tenant: @other)
    post "/help/tickets/#{theirs.id}/messages", params: {message: {body: "sneaky"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    assert_response :not_found
    assert_empty theirs.messages
  end

  test "a blank reply is rejected and shows the error" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    post "/help/tickets/#{ticket.id}/messages", params: {message: {body: ""}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    assert_response :unprocessable_entity
    assert_includes response.body, "Body can"
  end

  test "the engine can render inside a host layout that uses host route helpers" do
    SupportBot.layout = "host"
    get "/help/tickets", headers: {"X-User" => @alice.id}
    assert_response :success
    assert_select "a[href='/']", text: "Home"       # host root_path, not the engine's index
    assert_select "a[href='/faq']", text: "FAQ"
    assert_select "a[href='/help/tickets/new']"     # engine helpers still win
  ensure
    SupportBot.layout = "support_bot/application"
  end

  test "opening a ticket emails its owner a link back to it on the host they used" do
    host! "acme.example.com"
    perform_enqueued_jobs do
      post "/help/tickets", params: {ticket: {subject: "Login broken", body: "Help"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    end

    mail = ActionMailer::Base.deliveries.last
    assert_equal ["alice@example.com"], mail.to
    assert_match "Login broken", mail.subject
    assert_includes mail.text_part.body.to_s, "http://acme.example.com/help/tickets/#{SupportBot::Ticket.last.id}"
  end

  test "a reply from someone else emails the owner; the owner's own reply does not" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)

    assert_emails(1) do
      perform_enqueued_jobs do
        post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "Try clearing cache"}}, headers: {"X-User" => @bob.id, "X-Tenant" => @acme.id, "X-Staff" => "1"}
      end
    end
    mail = ActionMailer::Base.deliveries.last
    assert_equal ["alice@example.com"], mail.to
    assert_includes mail.text_part.body.to_s, "bob replied"
    assert_includes mail.text_part.body.to_s, "Try clearing cache"

    assert_emails(0) do
      perform_enqueued_jobs do
        post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "Thanks"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
      end
    end
  end

  test "importing tickets and replies in code emails nobody" do
    assert_emails(0) do
      perform_enqueued_jobs do
        ticket = SupportBot::Ticket.create!(subject: "imported", body: "b", user: @alice, tenant: @acme)
        ticket.messages.create!(body: "imported reply", user: @bob)
      end
    end
  end

  test "emails can be switched off, e.g. for one tenant" do
    quiet_tenant = @acme # the lambda runs inside the controller, so capture a local
    SupportBot.emails = -> { support_tenant != quiet_tenant }
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)

    assert_emails(0) do
      perform_enqueued_jobs do
        post "/help/tickets", params: {ticket: {subject: "s", body: "b"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
        post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "hi"}}, headers: {"X-User" => @bob.id, "X-Tenant" => @acme.id, "X-Staff" => "1"}
      end
    end
    assert_emails(1) do
      perform_enqueued_jobs do
        post "/help/tickets", params: {ticket: {subject: "s", body: "b"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @other.id}
      end
    end
  end

  test "owners without an email address are skipped instead of erroring" do
    nameless = User.create!(name: "no email")
    assert_emails(0) do
      perform_enqueued_jobs do
        post "/help/tickets", params: {ticket: {subject: "s", body: "b"}}, headers: {"X-User" => nameless.id}
      end
    end
    assert_response :redirect
  end

  test "default current_user falls back to Current.user for Rails auth hosts" do
    rails_auth_controller = Object.new # no current_user method, like the Rails 8 generator
    Current.user = @bob
    assert_equal @bob, rails_auth_controller.instance_exec(&SupportBot.current_user)
  ensure
    Current.reset
  end

  test "default authenticate calls require_authentication for Rails auth hosts" do
    called = false
    controller = Object.new
    controller.define_singleton_method(:require_authentication) { called = true }
    controller.singleton_class.send(:private, :require_authentication)
    controller.instance_exec(&SupportBot.authenticate)
    assert called
  end
end
