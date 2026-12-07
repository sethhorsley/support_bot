require "rails/generators"

module SupportBot
  module Generators
    # Copies the email templates into the app so they can be edited; the app's copies win.
    #   bin/rails g support_bot:mailer
    class MailerGenerator < Rails::Generators::Base
      source_root File.expand_path("../../../app/views/support_bot", __dir__)
      desc "Copies the email templates to app/views/support_bot/ticket_mailer so you can edit them."

      # @return [void]
      def copy_views = directory("ticket_mailer", "app/views/support_bot/ticket_mailer")
    end
  end
end
