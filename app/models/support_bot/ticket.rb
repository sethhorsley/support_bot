# A support ticket opened by a user, optionally within a tenant.
class SupportBot::Ticket < ActiveRecord::Base
  self.table_name = "support_bot_tickets"

  belongs_to :tenant, polymorphic: true, optional: true
  # No user for records imported from someone who isn't a user of the host app (see metadata).
  belongs_to :user, polymorphic: true, optional: true
  has_many :messages, -> { order(:send_at, :id) }, class_name: "SupportBot::Message", dependent: :destroy
  # Files the customer attached when opening the ticket. Only when the host has Active Storage.
  has_many_attached :attachments if respond_to?(:has_many_attached)
  # body and staff_notes are plain text. staff_notes are internal notes the tenant's staff keep on a
  # ticket; the engine never shows them to customers.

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

  # @return [String] display name of whoever opened the ticket
  def author_name = SupportBot.display_name(user, metadata)
end
