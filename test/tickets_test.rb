require "test_helper"

class TicketsTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  setup do
    SupportBot::Subscription.delete_all
    SupportBot::Message.delete_all
    SupportBot::Ticket.delete_all
    @alice = User.create!(name: "alice", email: "alice@example.com")
    @bob = User.create!(name: "bob", email: "bob@example.com")
    @acme = Account.create!(name: "acme")
    @other = Account.create!(name: "other")
    SupportBot.current_tenant = -> { Account.find_by(id: request.headers["X-Tenant"]) }
    SupportBot.staff = -> { request.headers["X-Staff"].present? }
    SupportBot.emails = -> { true }
    SupportBot.staff_recipients = ->(_ticket) { [] }
    SupportBot.staff_ticket_url = ->(ticket) { ticket_url(ticket) }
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

  test "a scheduled reply stays hidden from the customer, and unemailed, until its send time" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    reply = ticket.messages.create!(body: "Fixed tomorrow", user: @bob, send_at: 1.hour.from_now)
    headers = {"X-User" => @alice.id, "X-Tenant" => @acme.id}

    get "/help/tickets/#{ticket.id}", headers: headers
    refute_includes response.body, "Fixed tomorrow"

    travel 2.hours do
      get "/help/tickets/#{ticket.id}", headers: headers
      assert_includes response.body, "Fixed tomorrow"
    end

    SupportBot::TicketMailer.replied(reply, "http://x").deliver_later(wait_until: reply.send_at)
    assert_enqueued_with(job: SupportBot::MailDeliveryJob, at: reply.send_at)
  end

  test "a scheduled reply can't be set in the past" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    reply = ticket.messages.build(body: "late", user: @bob, send_at: 1.minute.ago)
    refute reply.save
    assert_includes reply.errors[:send_at], "must be in the future"
  end

  test "a scheduled reply deleted before its send time is not emailed and doesn't fail the job" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    reply = ticket.messages.create!(body: "never mind", user: @bob, send_at: 1.hour.from_now)
    SupportBot::TicketMailer.replied(reply, "http://x").deliver_later(wait_until: reply.send_at)
    reply.destroy!

    assert_emails(0) { perform_enqueued_jobs }
  end

  test "a reply cancelled after its email job has already loaded it is still not emailed" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    reply = ticket.messages.create!(body: "never mind", user: @bob, send_at: 1.hour.from_now)
    # the job holds the reply in memory (it was deserialized at its send time)...
    job = SupportBot::MailDeliveryJob.new("SupportBot::TicketMailer", "replied", "deliver_now", args: [reply, "http://x"])
    SupportBot::Message.where(id: reply.id).delete_all # ...when the cancel's delete commits

    assert_emails(0) { job.perform_now }
    sent = ticket.messages.create!(body: "here you go", user: @bob)
    assert_emails(1) { SupportBot::MailDeliveryJob.new("SupportBot::TicketMailer", "replied", "deliver_now", args: [sent, "http://x"]).perform_now }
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

  test "the default layout loads a bundled host's application.js" do
    get "/help/tickets/new", headers: {"X-User" => @alice.id}
    assert_select "head script[type=module][src='/javascripts/application.js']"
    assert_select "script[type=importmap]", count: 0
  end

  test "the default layout loads an importmap host's pins instead" do
    Rails.application.importmap.pin "application"
    get "/help/tickets/new", headers: {"X-User" => @alice.id}
    assert_select "head script[type=importmap]", text: /"application"/
    assert_select "script[src='/javascripts/application.js']", count: 0
  ensure
    Rails.application.importmap.packages.delete("application")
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

  test "the ticket list narrows by subject search and status, and sorts oldest first on request" do
    headers = {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    SupportBot::Ticket.create!(subject: "Quiz won't load", body: "x", user: @alice, tenant: @acme, created_at: 2.days.ago)
    SupportBot::Ticket.create!(subject: "Refund please", body: "x", user: @alice, tenant: @acme, status: :closed, created_at: 1.day.ago)

    get "/help/tickets", params: {q: "QUIZ"}, headers: headers
    assert_includes response.body, "Quiz won"
    refute_includes response.body, "Refund please"

    get "/help/tickets", params: {status: "closed"}, headers: headers
    assert_includes response.body, "Refund please"
    refute_includes response.body, "Quiz won"

    get "/help/tickets", params: {sort: "oldest"}, headers: headers
    assert_operator response.body.index("Quiz won"), :<, response.body.index("Refund please")
  end

  test "a ticket imported from someone who isn't a user keeps them in metadata and names them" do
    ticket = SupportBot::Ticket.create!(subject: "Emailed in", body: "x", tenant: @acme,
      metadata: {from_name: "Pat Stranger", from_email: "pat@nowhere.test"})
    reply = ticket.messages.create!(body: "y", metadata: {from_email: "pat@nowhere.test"})

    assert_nil ticket.user
    assert_equal ["Pat Stranger", "pat@nowhere.test"], [ticket.author_name, reply.author_name]
    assert_emails(0) { perform_enqueued_jobs { SupportBot::TicketMailer.created(ticket, "/").deliver_later } }
  end

  test "opening a ticket emails the staff the host names, linking to the staff view, but not whoever opened it" do
    carol = User.create!(name: "carol", email: "carol@example.com")
    staff = [@bob, carol, @alice] # alice opens the ticket, so she gets only her own confirmation
    SupportBot.staff_recipients = ->(_ticket) { staff }
    SupportBot.staff_ticket_url = ->(ticket) { "https://admin.example.com/tickets/#{ticket.id}" }

    perform_enqueued_jobs do
      post "/help/tickets", params: {ticket: {subject: "Login broken", body: "Help"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    end

    staff_mails = ActionMailer::Base.deliveries.select { it.subject == "New support ticket: Login broken" }
    assert_equal ["bob@example.com", "carol@example.com"], staff_mails.flat_map(&:to).sort
    assert_includes staff_mails.first.text_part.body.to_s, "https://admin.example.com/tickets/#{SupportBot::Ticket.last.id}"
    assert_equal ["alice@example.com"], (ActionMailer::Base.deliveries - staff_mails).flat_map(&:to)
  end

  test "staff get no new-ticket emails unless the host names them" do
    assert_emails(1) do # the owner's confirmation only
      perform_enqueued_jobs do
        post "/help/tickets", params: {ticket: {subject: "s", body: "b"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
      end
    end
  end

  test "a reply emails the ticket's subscribers, except whoever wrote it" do
    carol = User.create!(name: "carol", email: "carol@example.com")
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    ticket.subscribe(@bob)
    ticket.subscribe(carol)

    perform_enqueued_jobs do
      post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "Still broken"}}, headers: {"X-User" => @bob.id, "X-Tenant" => @acme.id, "X-Staff" => "1"}
    end

    staff_mails = ActionMailer::Base.deliveries.select { it.subject.start_with?("New reply on support ticket") }
    assert_equal [["carol@example.com"]], staff_mails.map(&:to)
    assert_includes staff_mails.first.text_part.body.to_s, "Still broken"
  end

  test "subscribing twice keeps one subscription, and unsubscribing removes it" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    2.times { ticket.subscribe(@bob) }
    assert_equal [@bob], ticket.subscribers
    assert ticket.subscribed?(@bob)

    ticket.unsubscribe(@bob)
    refute ticket.subscribed?(@bob)
  end

  test "switching emails off also stops staff emails" do
    SupportBot.emails = -> { false }
    SupportBot.staff_recipients = ->(_ticket) { [@bob] }
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    ticket.subscribe(@bob)

    assert_emails(0) do
      perform_enqueued_jobs do
        post "/help/tickets", params: {ticket: {subject: "s", body: "b"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
        post "/help/tickets/#{ticket.id}/messages", params: {message: {body: "hi"}}, headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
      end
    end
  end

  test "a staff member added to a ticket is told who added them" do
    ticket = SupportBot::Ticket.create!(subject: "Login broken", body: "b", user: @alice, tenant: @acme)
    mail = SupportBot::TicketMailer.staff_added(ticket, "https://admin.example.com/t", @bob, @alice).deliver_now

    assert_equal ["bob@example.com"], mail.to
    assert_equal "alice added you to a support ticket: Login broken", mail.subject
    assert_includes mail.text_part.body.to_s, "https://admin.example.com/t"
  end

  test "internal notes are staff-only: never shown to the customer or counted as sent" do
    ticket = SupportBot::Ticket.create!(subject: "s", body: "b", user: @alice, tenant: @acme)
    ticket.messages.create!(body: "Visible reply", user: @bob)
    ticket.messages.create!(body: "Refunded, don't mention it", user: @bob, internal: true)

    assert_equal ["Visible reply"], ticket.messages.sent.map(&:body)
    assert_equal ["Refunded, don't mention it"], ticket.messages.notes.map(&:body)

    get "/help/tickets/#{ticket.id}", headers: {"X-User" => @alice.id, "X-Tenant" => @acme.id}
    assert_includes response.body, "Visible reply"
    refute_includes response.body, "Refunded"
  end
end
