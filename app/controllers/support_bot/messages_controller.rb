# Adds replies to a ticket's thread.
class SupportBot::MessagesController < SupportBot::ApplicationController
  # POST /tickets/:ticket_id/messages
  def create
    @ticket = tickets.find(params[:ticket_id])
    @message = SupportBot::Message.new(params.expect(message: [:body, attachments: []]).merge(ticket: @ticket, user: support_user))
    if @message.save
      if support_emails? && @message.user != @ticket.user # owners don't need an email about their own reply
        SupportBot::TicketMailer.replied(@message, ticket_url(@ticket, anchor: dom_id(@message))).deliver_later
      end
      if support_emails?
        (@ticket.subscribers - [@message.user]).each do |subscriber|
          SupportBot::TicketMailer.staff_replied(@message, staff_ticket_url(@ticket), subscriber).deliver_later
        end
      end
      redirect_to ticket_path(@ticket, anchor: dom_id(@message))
    else
      render "support_bot/tickets/show", status: :unprocessable_entity
    end
  end

  private

  def dom_id(...) = ActionView::RecordIdentifier.dom_id(...)
end
