require "rails/generators"

module SupportBot
  module Generators
    # Copies the support pages into the app so they can be edited; the app's copies win.
    #   bin/rails g support_bot:views
    class ViewsGenerator < Rails::Generators::Base
      source_root File.expand_path("../../../app/views/support_bot", __dir__)
      desc "Copies the support pages to app/views/support_bot/tickets so you can edit them."

      # @return [void]
      def copy_views = directory("tickets", "app/views/support_bot/tickets")
    end
  end
end
