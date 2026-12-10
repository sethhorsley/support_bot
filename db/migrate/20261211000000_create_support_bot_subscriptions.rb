# Staff who follow a ticket: each is emailed about its new replies (see SupportBot::Ticket#subscribers).
class CreateSupportBotSubscriptions < ActiveRecord::Migration[8.0]
  def change
    create_table :support_bot_subscriptions do |t|
      t.references :ticket, null: false, foreign_key: {to_table: :support_bot_tickets}
      t.references :user, polymorphic: true, null: false
      t.timestamps
    end
    add_index :support_bot_subscriptions, [:ticket_id, :user_type, :user_id], unique: true, name: "index_support_bot_subscriptions_uniqueness"
  end
end
