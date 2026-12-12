# Internal notes: staff-only messages on a ticket, with their author and time like any reply. The
# engine never shows them to customers, emails them, or pushes them to the customer's live thread.
# Each ticket's old staff_notes text becomes one internal note (no author, "Staff notes") at the
# ticket's last update. The staff_notes column stays for now; it's no longer written.
class AddInternalToSupportBotMessages < ActiveRecord::Migration[8.0]
  def up
    add_column :support_bot_messages, :internal, :boolean, default: false, null: false
    execute <<~SQL
      INSERT INTO support_bot_messages (ticket_id, body, internal, metadata, send_at, created_at, updated_at)
      SELECT id, staff_notes, TRUE, '{"from_name": "Staff notes"}', updated_at, updated_at, updated_at
      FROM support_bot_tickets
      WHERE staff_notes IS NOT NULL AND staff_notes <> ''
    SQL
  end

  def down
    # Without the column, notes would read as replies the customer can see.
    execute "DELETE FROM support_bot_messages WHERE internal = TRUE"
    remove_column :support_bot_messages, :internal
  end
end
