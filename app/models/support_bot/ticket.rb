# A support ticket opened by a user, optionally within a tenant.
class SupportBot::Ticket < ActiveRecord::Base
  self.table_name = "support_bot_tickets"

  belongs_to :tenant, polymorphic: true, optional: true
  # No user for records imported from someone who isn't a user of the host app (see metadata).
  belongs_to :user, polymorphic: true, optional: true
  has_many :messages, -> { order(:send_at, :id) }, class_name: "SupportBot::Message", dependent: :destroy
  # Files the customer attached when opening the ticket. Only when the host has Active Storage.
  has_many_attached :attachments if respond_to?(:has_many_attached)
  # Staff following the ticket. The engine emails them about new replies; hosts add and remove them.
  has_many :subscriptions, class_name: "SupportBot::Subscription", dependent: :delete_all
  # body is plain text. staff_notes is the old single notes field and is no longer written: notes
  # are internal messages now (see SupportBot::Message), and the upgrade moved its text into one.

  enum :status, [:open, :closed]

  validates :subject, :body, presence: true

  # Tickets visible in a context: staff see the whole tenant, everyone else only their own.
  # @param tenant [ActiveRecord::Base, nil]
  # @param user [ActiveRecord::Base]
  # @param staff [Boolean] whether the user may see every ticket in the tenant
  # @return [ActiveRecord::Relation]
  def self.visible_to(tenant:, user:, staff: false)
    scope = where(tenant: tenant)
    (staff && tenant) ? scope : scope.where(user: user)
  end

  # Follows the ticket. Does nothing if the user already does.
  # @param user [ActiveRecord::Base]
  # @return [SupportBot::Subscription]
  def subscribe(user) = subscriptions.create_or_find_by!(user: user)

  # @param user [ActiveRecord::Base]
  def unsubscribe(user) = subscriptions.where(user: user).delete_all

  # @param user [ActiveRecord::Base]
  # @return [Boolean]
  def subscribed?(user) = subscriptions.exists?(user: user)

  # @return [Array<ActiveRecord::Base>] users following the ticket
  def subscribers = subscriptions.includes(:user).filter_map(&:user)

  # @return [String] display name of whoever opened the ticket
  def author_name = SupportBot.display_name(user, metadata)
end
