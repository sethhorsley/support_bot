# Base controller for the engine: host auth, current user/tenant, and ticket scoping.
class SupportBot::ApplicationController < SupportBot.parent_controller.constantize
  layout -> { SupportBot.layout }

  before_action { instance_exec(&SupportBot.authenticate) }
  before_action { head :unauthorized unless support_user }

  helper_method :support_user, :support_tenant

  private

  # @return [ActiveRecord::Base, nil]
  def support_user = @support_user ||= instance_exec(&SupportBot.current_user)

  # @return [ActiveRecord::Base, nil]
  def support_tenant = @support_tenant ||= instance_exec(&SupportBot.current_tenant)

  # @return [ActiveRecord::Relation] tickets the current user may see
  def tickets = SupportBot::Ticket.visible_to(tenant: support_tenant, user: support_user)
end
