class CreateSupportBotTickets < ActiveRecord::Migration[8.0]
  def change
    create_table :support_bot_tickets do |t|
      t.references :tenant, polymorphic: true
      t.references :user, polymorphic: true, null: false
      t.string :subject, null: false
      t.text :body, null: false
      t.integer :status, null: false, default: 0
      t.timestamps
    end
  end
end
