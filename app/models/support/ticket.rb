# A support ticket opened by a user, optionally within a tenant.
class Support::Ticket < ActiveRecord::Base
  self.table_name = "support_tickets"

  belongs_to :tenant, polymorphic: true, optional: true
  belongs_to :user, polymorphic: true

  enum :status, [:open, :closed]

  validates :subject, :body, presence: true

  # Tickets visible in a context: everything in the tenant, or the user's own when there is no tenant.
  # @param tenant [ActiveRecord::Base, nil]
  # @param user [ActiveRecord::Base]
  # @return [ActiveRecord::Relation]
  def self.visible_to(tenant:, user:)
    tenant ? where(tenant: tenant) : where(tenant: nil, user: user)
  end
end
