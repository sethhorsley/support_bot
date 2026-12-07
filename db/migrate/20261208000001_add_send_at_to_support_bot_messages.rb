# When a reply reaches the customer. Usually its creation time; staff can set a later time
# to schedule it, and it stays hidden from the customer, and unemailed, until then.
class AddSendAtToSupportBotMessages < ActiveRecord::Migration[8.0]
  def up
    add_column :support_bot_messages, :send_at, :datetime
    execute "UPDATE support_bot_messages SET send_at = created_at"
    change_column_null :support_bot_messages, :send_at, false
  end

  def down
    remove_column :support_bot_messages, :send_at
  end
end
