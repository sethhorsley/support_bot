# SupportBot

Mountable support tickets engine. Works with Devise and the Rails 8 auth generator with no config.

Ticket and reply bodies, and staff notes, are plain text columns. Pages and emails show them escaped, with line breaks kept.

The default layout loads your app's JavaScript (Turbo, live replies) for either setup: your importmap pins with importmap-rails, otherwise the bundled `application.js` from jsbundling (esbuild, bun, rollup, webpack). With your own `layout`, load your JavaScript there as usual.

## Install

```ruby
# Gemfile
gem "support_bot", github: "sethhorsley/support_bot"
```

```sh
bin/rails support_bot:install:migrations && bin/rails db:migrate
```

```ruby
# config/routes.rb — mount anywhere, as many times as you like
mount SupportBot::Engine, at: "/support"
```

## Configure (all optional)

```ruby
# config/initializers/support_bot.rb — lambdas run inside the controller
SupportBot.configure do |c|
  c.current_tenant = -> { Current.tenant }          # default: none
  c.staff = -> { current_user.admin? }              # default: false (who sees every ticket in the tenant)
  c.current_user = -> { current_user }              # default: current_user, else Current.user
  c.authenticate = -> { authenticate_user! }        # default: authenticate_user!, else require_authentication
  c.parent_controller = "::ApplicationController"
  c.parent_mailer = "::ApplicationMailer"          # emails use its from address and layout
  c.emails = -> { true }                            # return false to send no emails, to customers or staff (all, or per tenant)
  c.layout = "support_bot/application"            # or your own layout; its route helpers keep working
  c.staff_message_partial = "support_bot/tickets/message" # your staff view of a reply, for live updates
  c.staff_recipients = ->(ticket) { ticket.tenant.admins } # default: none (no staff emails)
  c.staff_ticket_url = ->(ticket) { admin_ticket_url(ticket) } # default: the engine's ticket page
end
```

The ticket's owner is emailed (via `deliver_later`) when they open a ticket and whenever someone else replies. Only the engine's pages send email: tickets created in code (imports, console) never do.

Replies have a `send_at` (default: now). A reply with a future `send_at` is scheduled: the customer doesn't see it until then. To email it at that time, deliver it with `SupportBot::TicketMailer.replied(message, url).deliver_later(wait_until: message.send_at)`; deleting the reply first cancels the email. To cancel without racing the send time, lock and re-check: `message.with_lock { message.scheduled? && message.destroy! }`. The delivery job takes the same lock, so a reply is never both cancelled and emailed.

Users see only their own tickets. Staff (when `staff` returns true and there is a tenant) see every ticket in the tenant, with who opened it.

The ticket list takes `q` (searches subjects), `status` (`open`/`closed`) and `sort=oldest` (default: newest first).

Staff can leave internal notes on a ticket: messages with `internal: true` (`ticket.messages.notes`). The engine never shows them to customers, emails them, or pushes them to the customer's live thread, and `ticket.messages.sent` excludes them; show them in your own staff pages, and create them there (the engine's reply form never sets `internal`). The old `staff_notes` column is no longer written: the upgrade migration moves its text into an internal note with no author, named "Staff notes". After upgrading, run `bin/rails support_bot:install:migrations db:migrate`.

### Live updates (with turbo-rails)

If your app uses turbo-rails, each reply is pushed over Turbo Streams to the element with id `dom_id(ticket, :messages)`:

- `turbo_stream_from ticket, :customer` gets `support_bot/tickets/_message` once the reply's `send_at` arrives. The engine's ticket page already subscribes.
- `turbo_stream_from ticket, :staff` gets `staff_message_partial` at once (scheduled replies too), then a replace at `send_at`.

Wrap bulk imports in `SupportBot::Message.suppressing_turbo_broadcasts { ... }` to send nothing.

### Imported tickets

Tickets and replies have a `metadata` JSON column for where they came from. Their `user` is optional, so a sender who isn't one of your users can be kept as `metadata["from_name"]` / `metadata["from_email"]`; `author_name` falls back to those. The engine's pages always set a user. After upgrading, run `bin/rails support_bot:install:migrations db:migrate`.

### Staff emails and subscriptions

When someone opens a ticket on the engine's pages, each user `staff_recipients` returns is emailed (`TicketMailer.staff_created`), except whoever opened it. The default returns none, which turns these emails off.

Staff can follow a ticket: `ticket.subscribe(user)`, `ticket.unsubscribe(user)`, `ticket.subscribed?(user)`, `ticket.subscribers`. When a reply is posted on the engine's pages, every subscriber except its author is emailed (`TicketMailer.staff_replied`). The engine has no staff pages, so add and remove subscribers from yours, and send `staff_replied` for replies your pages post. `TicketMailer.staff_added(ticket, url, user, added_by)` tells someone they were added. After upgrading, run `bin/rails support_bot:install:migrations db:migrate`.

Staff emails link to `staff_ticket_url`. Override `support_bot/ticket_mailer/_staff_footer` (html and text) to say why staff got the email and how to stop; `action_name` says which email it is.

### Attachments

When your app has Active Storage, tickets and replies have `has_many_attached :attachments`, and the engine's create actions accept `ticket[attachments][]` / `message[attachments][]`. The default templates don't show them: add a `file_field :attachments, multiple: true` and list `attachments` in your own templates.

## Customize the templates

Copy the gem's templates into your app and edit them there; your copies win:

```sh
bin/rails g support_bot:views     # the pages (app/views/support_bot/tickets)
bin/rails g support_bot:mailer    # the emails (app/views/support_bot/ticket_mailer)
```

## Test

```sh
bundle install && bundle exec rake
```
