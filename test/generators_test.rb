require "test_helper"
require "rails/generators/test_case"
require "generators/support_bot/views_generator"
require "generators/support_bot/mailer_generator"

MAILER_TEMPLATES = %w[created.html.erb created.text.erb replied.html.erb replied.text.erb].map { "app/views/support_bot/ticket_mailer/#{it}" }
PAGE_TEMPLATES = %w[index.html.erb new.html.erb show.html.erb].map { "app/views/support_bot/tickets/#{it}" }

# The generators are how apps take over the gem's templates, so each must copy
# exactly its own files, unchanged, and nothing else.
class ViewsGeneratorTest < Rails::Generators::TestCase
  tests SupportBot::Generators::ViewsGenerator
  destination File.expand_path("../tmp/generator", __dir__)
  setup :prepare_destination

  test "copies only the pages, unchanged" do
    run_generator
    PAGE_TEMPLATES.each { assert_file it }
    MAILER_TEMPLATES.each { assert_no_file it }
    assert_file PAGE_TEMPLATES.last, File.read(File.expand_path("../app/views/support_bot/tickets/show.html.erb", __dir__))
  end
end

class MailerGeneratorTest < Rails::Generators::TestCase
  tests SupportBot::Generators::MailerGenerator
  destination File.expand_path("../tmp/generator", __dir__)
  setup :prepare_destination

  test "copies only the email templates, unchanged" do
    run_generator
    MAILER_TEMPLATES.each { assert_file it }
    PAGE_TEMPLATES.each { assert_no_file it }
    assert_file MAILER_TEMPLATES.last, File.read(File.expand_path("../app/views/support_bot/ticket_mailer/replied.text.erb", __dir__))
  end
end
