# Emails the person who opened a ticket. Links are built by the controller from the
# request, so they point at whichever host (e.g. a tenant's own domain) the ticket came from.
class SupportBot::TicketMailer < SupportBot.parent_mailer.constantize
  self.delivery_job = SupportBot::MailDeliveryJob

  # Confirms a new ticket to whoever opened it.
  # @param ticket [SupportBot::Ticket]
  # @param url [String] link to the ticket
  def created(ticket, url)
    @ticket, @url = ticket, url
    to_owner "We received your support request: #{ticket.subject}"
  end

  # Tells the ticket's owner someone replied. For a scheduled reply, deliver it with
  # `deliver_later(wait_until: message.send_at)`.
  # @param message [SupportBot::Message]
  # @param url [String] link to the reply
  def replied(message, url)
    @message, @ticket, @url = message, message.ticket, url
    to_owner "New reply to your support request: #{@ticket.subject}"
  end

  private

  # Skips delivery when the owner has no email address.
  def to_owner(subject)
    email = @ticket.user.try(:email).presence
    mail(to: email, subject: subject) if email
  end
end
