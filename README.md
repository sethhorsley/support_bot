# Support

Mountable support tickets engine. Works with Devise and the Rails 8 auth generator with no config.

## Install

```ruby
# Gemfile
gem "support", path: "lib/support"
```

```sh
bin/rails support:install:migrations && bin/rails db:migrate
```

```ruby
# config/routes.rb — mount anywhere, as many times as you like
mount Support::Engine, at: "/support"
```

## Configure (all optional)

```ruby
# config/initializers/support.rb — lambdas run inside the controller
Support.configure do |c|
  c.current_tenant = -> { Current.tenant }          # default: none (users see only their own tickets)
  c.current_user = -> { current_user }              # default: current_user, else Current.user
  c.authenticate = -> { authenticate_user! }        # default: authenticate_user!, else require_authentication
  c.parent_controller = "::ApplicationController"
  c.layout = "support/application"
end
```

With a tenant, everyone in that tenant sees all of its tickets. Without one, users see only their own.

## Test

```sh
cd lib/support && bundle exec ruby -Itest test/tickets_test.rb
```
