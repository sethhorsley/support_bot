require "support_bot/version"
require "support_bot/engine"

# Mountable support tickets engine.
#
# Works with Devise (`current_user` / `authenticate_user!`) and the Rails 8
# authentication generator (`Current.user` / `require_authentication`) out of the box.
module SupportBot
  # Controller the engine's controllers inherit from, so host auth before_actions apply.
  mattr_accessor :parent_controller, default: "::ApplicationController"

  # Mailer the engine's mailers inherit from, so the host's from address and email layout apply.
  mattr_accessor :parent_mailer, default: "::ApplicationMailer"

  # Layout used by the engine's views.
  mattr_accessor :layout, default: "support_bot/application"

  # Returns the signed-in user, evaluated in the controller.
  mattr_accessor :current_user, default: -> {
    if respond_to?(:current_user, true) then send(:current_user)
    elsif defined?(::Current) && ::Current.respond_to?(:user) then ::Current.user
    end
  }

  # Returns the current tenant (any model) or nil, evaluated in the controller.
  mattr_accessor :current_tenant, default: -> {}

  # Returns true when the current user may see every ticket in the tenant
  # (e.g. the tenant's admins), evaluated in the controller. Everyone else sees only their own.
  mattr_accessor :staff, default: -> { false }

  # Whether to email ticket owners about new tickets and replies, evaluated in the controller.
  # Return false to turn emails off (everywhere, or per tenant). Records created outside the
  # engine's pages (imports, console, scripts) never send email.
  mattr_accessor :emails, default: -> { true }

  # Forces sign-in, evaluated in the controller.
  mattr_accessor :authenticate, default: -> {
    if respond_to?(:authenticate_user!, true) then send(:authenticate_user!)
    elsif respond_to?(:require_authentication, true) then send(:require_authentication)
    end
  }

  # @param user [Object] a ticket or message author
  # @return [String] the user's name, else email, else "User #id"
  def self.display_name(user)
    user.try(:name).presence || user.try(:email).presence || "User ##{user.id}"
  end

  # @yield [SupportBot] configuration block
  def self.configure
    yield self
  end
end
