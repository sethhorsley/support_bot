# A staff member following a ticket, who is emailed about its new replies.
class SupportBot::Subscription < ActiveRecord::Base
  self.table_name = "support_bot_subscriptions"

  belongs_to :ticket, class_name: "SupportBot::Ticket"
  belongs_to :user, polymorphic: true
end
