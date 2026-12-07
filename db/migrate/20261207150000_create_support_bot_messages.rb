class CreateSupportBotMessages < ActiveRecord::Migration[7.2]
  def change
    create_table :support_bot_messages do |t|
      t.references :ticket, null: false, foreign_key: {to_table: :support_bot_tickets}
      t.references :user, polymorphic: true, null: false
      t.text :body, null: false
      t.timestamps
    end
  end
end
