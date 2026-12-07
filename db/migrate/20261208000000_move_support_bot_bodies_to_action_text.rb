# Ticket and message bodies become Action Text rich text, so hosts can use a rich text
# editor (Trix, Lexxy, ...). Existing plain-text bodies are kept as escaped paragraphs.
class MoveSupportBotBodiesToActionText < ActiveRecord::Migration[8.0]
  TABLES = {"SupportBot::Ticket" => :support_bot_tickets, "SupportBot::Message" => :support_bot_messages}

  def up
    TABLES.each do |type, table|
      rows = select_rows("SELECT id, body FROM #{table}").map do |id, body|
        {record_type: type, record_id: id, name: "body", body: "<p>#{ERB::Util.h(body).gsub(/\r?\n/, "<br>")}</p>"}
      end
      ActionText::RichText.insert_all!(rows) if rows.any? # no callbacks, so tickets keep their updated_at
      remove_column table, :body
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
