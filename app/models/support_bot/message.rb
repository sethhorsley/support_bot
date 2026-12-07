# A reply in a ticket's thread. send_at defaults to now; a reply with a future send_at is
# scheduled: the customer doesn't see it, and isn't emailed about it, until then.
class SupportBot::Message < ActiveRecord::Base
  self.table_name = "support_bot_messages"

  belongs_to :ticket, class_name: "SupportBot::Ticket", touch: true
  belongs_to :user, polymorphic: true
  has_rich_text :body

  validates :body, presence: true
  validate :send_at_in_future, on: :create, if: :send_at
  before_create { self.send_at ||= Time.current }

  # Replies the customer can see: those whose send time has come.
  scope :sent, -> { where(send_at: ..Time.current) }

  # @return [String] display name for the author
  def author_name = SupportBot.display_name(user)

  # @return [Boolean] whether the reply is waiting to be sent
  def scheduled? = send_at&.future? || false

  private

  def send_at_in_future
    errors.add(:send_at, "must be in the future") unless send_at.future?
  end
end
