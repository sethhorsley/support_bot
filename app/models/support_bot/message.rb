# A reply in a ticket's thread.
class SupportBot::Message < ActiveRecord::Base
  self.table_name = "support_bot_messages"

  belongs_to :ticket, class_name: "SupportBot::Ticket", touch: true
  belongs_to :user, polymorphic: true

  validates :body, presence: true

  # @return [String] display name for the author
  def author_name = SupportBot.display_name(user)
end
