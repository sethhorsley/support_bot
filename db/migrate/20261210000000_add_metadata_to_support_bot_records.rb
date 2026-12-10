# Tickets and replies created outside the engine's pages (e.g. imported emails) keep where they
# came from in metadata. Their author may not be a user of the host app: then user is nil and the
# sender's name/email stay in metadata (see #author_name).
class AddMetadataToSupportBotRecords < ActiveRecord::Migration[8.0]
  def change
    json = connection.adapter_name.match?(/postg/i) ? :jsonb : :json
    %i[support_bot_tickets support_bot_messages].each do |table|
      add_column table, :metadata, json, default: {}, null: false
      change_column_null table, :user_type, true
      change_column_null table, :user_id, true
    end
  end
end
