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

  # Tells a staff member about a new ticket (see SupportBot.staff_recipients).
  # @param ticket [SupportBot::Ticket]
  # @param url [String] link to the ticket for staff (see SupportBot.staff_ticket_url)
  # @param recipient [ActiveRecord::Base] the staff member
  def staff_created(ticket, url, recipient)
    @ticket, @url, @recipient = ticket, url, recipient
    to recipient, "New support ticket: #{ticket.subject}"
  end

  # Tells a ticket's subscriber about a new reply. For a scheduled reply, deliver it with
  # `deliver_later(wait_until: message.send_at)`.
  # @param message [SupportBot::Message]
  # @param url [String] link to the ticket for staff
  # @param recipient [ActiveRecord::Base] the subscriber
  def staff_replied(message, url, recipient)
    @message, @ticket, @url, @recipient = message, message.ticket, url, recipient
    to recipient, "New reply on support ticket: #{@ticket.subject}"
  end

  # Tells a staff member someone subscribed them to a ticket.
  # @param ticket [SupportBot::Ticket]
  # @param url [String] link to the ticket for staff
  # @param recipient [ActiveRecord::Base] the staff member who was added
  # @param added_by [ActiveRecord::Base] who added them
  def staff_added(ticket, url, recipient, added_by)
    @ticket, @url, @recipient, @added_by = ticket, url, recipient, added_by
    to recipient, "#{SupportBot.display_name(added_by)} added you to a support ticket: #{ticket.subject}"
  end

  private

  # Skips delivery when the owner has no email address.
  def to_owner(subject) = to(@ticket.user, subject)

  # Skips delivery when the user has no email address.
  def to(user, subject)
    email = user.try(:email).presence
    mail(to: email, subject: subject) if email
  end
end
