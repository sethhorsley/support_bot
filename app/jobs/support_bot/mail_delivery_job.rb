# Delivers ticket emails. A scheduled reply deleted before its send time is skipped
# instead of failing the job.
#
# A reply email also locks the reply's row while it delivers and skips the email if the row is
# gone. Hosts that cancel a scheduled reply should take the same lock and re-check `scheduled?`
# before deleting (`message.with_lock { message.scheduled? && message.destroy! }`). Whichever runs
# first wins, so a reply is never both cancelled and emailed.
class SupportBot::MailDeliveryJob < ActionMailer::MailDeliveryJob
  discard_on ActiveJob::DeserializationError

  def perform(mailer, mail_method, delivery_method, args:, kwargs: nil, params: nil)
    reply = args.find { it.is_a?(SupportBot::Message) }
    return super unless reply

    SupportBot::Message.transaction do
      # Deleted (cancelled) after this job loaded it: send nothing.
      super if SupportBot::Message.lock.find_by(id: reply.id)
    end
  end
end
