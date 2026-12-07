require "test_helper"

# Bodies moved from plain text columns to Action Text: existing tickets must keep their
# text, with any HTML in it escaped rather than rendered.
class MigrationTest < ActiveSupport::TestCase
  test "plain-text bodies become escaped rich text paragraphs" do
    ActiveRecord::Migration.suppress_messages do
      ActiveRecord::Migration.add_column :support_bot_tickets, :body, :text
      ActiveRecord::Migration.add_column :support_bot_messages, :body, :text
    end
    SupportBot::Ticket.reset_column_information
    user = User.create!(name: "legacy")
    id = SupportBot::Ticket.insert!({subject: "old", body: "a <b>\nline two", user_type: "User", user_id: user.id, status: 0,
      created_at: Time.current, updated_at: Time.current}).first["id"]

    ActiveRecord::Migration.suppress_messages { MoveSupportBotBodiesToActionText.new.up }
    SupportBot::Ticket.reset_column_information

    assert_equal "<p>a &lt;b&gt;<br>line two</p>", SupportBot::Ticket.find(id).body.body.to_html
    refute_includes SupportBot::Ticket.column_names, "body"
  end
end
