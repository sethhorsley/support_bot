# Delivers ticket emails. A scheduled reply deleted before its send time is skipped
# instead of failing the job.
class SupportBot::MailDeliveryJob < ActionMailer::MailDeliveryJob
  discard_on ActiveJob::DeserializationError
end
