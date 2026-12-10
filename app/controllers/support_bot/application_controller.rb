# Base controller for the engine: host auth, current user/tenant, and ticket scoping.
class SupportBot::ApplicationController < SupportBot.parent_controller.constantize
  layout -> { SupportBot.layout }
  helper SupportBot::MainAppRoutesHelper, SupportBot::JavascriptHelper

  before_action { instance_exec(&SupportBot.authenticate) }
  before_action { head :unauthorized unless support_user }

  helper_method :support_user, :support_tenant, :support_staff?

  private

  # @return [ActiveRecord::Base, nil]
  def support_user = @support_user ||= instance_exec(&SupportBot.current_user)

  # @return [ActiveRecord::Base, nil]
  def support_tenant = @support_tenant ||= instance_exec(&SupportBot.current_tenant)

  # @return [Boolean] whether the user sees every ticket in the tenant
  def support_staff? = @support_staff.nil? ? (@support_staff = !!instance_exec(&SupportBot.staff)) : @support_staff

  # @return [Boolean] whether to send ticket emails for this request
  def support_emails? = !!instance_exec(&SupportBot.emails)

  # @param ticket [SupportBot::Ticket]
  # @return [String] link to the ticket for staff emails
  def staff_ticket_url(ticket) = instance_exec(ticket, &SupportBot.staff_ticket_url)

  # @return [ActiveRecord::Relation] tickets the current user may see
  def tickets = SupportBot::Ticket.visible_to(tenant: support_tenant, user: support_user, staff: support_staff?)
end
