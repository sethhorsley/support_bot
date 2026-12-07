# SupportBot

Mountable support tickets engine. Works with Devise and the Rails 8 auth generator with no config.

## Install

```ruby
# Gemfile
gem "support_bot", path: "lib/support_bot"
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
  c.current_tenant = -> { Current.tenant }          # default: none (users see only their own tickets)
  c.current_user = -> { current_user }              # default: current_user, else Current.user
  c.authenticate = -> { authenticate_user! }        # default: authenticate_user!, else require_authentication
  c.parent_controller = "::ApplicationController"
  c.layout = "support_bot/application"
end
```

With a tenant, everyone in that tenant sees all of its tickets. Without one, users see only their own.

## Test

```sh
cd lib/support_bot && bundle exec ruby -Itest test/tickets_test.rb
```
