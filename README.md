# SupportBot

Mountable support tickets engine. Works with Devise and the Rails 8 auth generator with no config.

Ticket and reply bodies are Action Text rich text, so the host needs Action Text installed (`bin/rails action_text:install`). The forms use `rich_textarea`, so they get whichever editor the host has configured (Trix, Lexxy, ...).

The default layout loads your app's JavaScript (which starts the editor) for either setup: your importmap pins with importmap-rails, otherwise the bundled `application.js` from jsbundling (esbuild, bun, rollup, webpack). With your own `layout`, load your JavaScript there as usual.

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
  c.emails = -> { true }                            # return false to send no emails (all, or per tenant)
  c.layout = "support_bot/application"            # or your own layout; its route helpers keep working
end
```

The ticket's owner is emailed (via `deliver_later`) when they open a ticket and whenever someone else replies. Only the engine's pages send email: tickets created in code (imports, console) never do.

Replies have a `send_at` (default: now). A reply with a future `send_at` is scheduled: the customer doesn't see it until then. To email it at that time, deliver it with `SupportBot::TicketMailer.replied(message, url).deliver_later(wait_until: message.send_at)`; deleting the reply first cancels the email.

Users see only their own tickets. Staff (when `staff` returns true and there is a tenant) see every ticket in the tenant, with who opened it.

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
