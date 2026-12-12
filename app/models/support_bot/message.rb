# A reply in a ticket's thread. send_at defaults to now; a reply with a future send_at is
# scheduled: the customer doesn't see it, and isn't emailed about it, until then.
# An internal message is a note for the tenant's staff: the customer never sees it.
class SupportBot::Message < ActiveRecord::Base
  self.table_name = "support_bot_messages"

  belongs_to :ticket, class_name: "SupportBot::Ticket", touch: true
  # No user for records imported from someone who isn't a user of the host app (see metadata).
  belongs_to :user, polymorphic: true, optional: true
  # Files attached to the reply. Only when the host has Active Storage.
  has_many_attached :attachments if respond_to?(:has_many_attached)

  validates :body, presence: true
  validate :send_at_in_future, on: :create, if: :send_at
  before_create { self.send_at ||= Time.current }

  # Live threads, when the host uses turbo-rails. Each reply is pushed to the ticket's two Turbo
  # Streams, appended to the element with id dom_id(ticket, :messages):
  # - [ticket, :staff] (SupportBot.staff_message_partial): at once, scheduled or not, then replaced at
  #   its send_at so it no longer reads as scheduled.
  # - [ticket, :customer] (support_bot/tickets/_message): only at send_at, when its email goes out.
  #   Never for internal notes.
  # A deleted scheduled reply's pending broadcasts are dropped (Turbo's jobs discard missing records),
  # and nothing is broadcast inside Message.suppressing_turbo_broadcasts (e.g. bulk imports).
  after_create_commit :broadcast_reply, if: :broadcasts?
  after_destroy_commit :broadcast_removal, if: :broadcasts?

  # Replies the customer can see: not internal notes, and their send time has come.
  scope :sent, -> { where(internal: false, send_at: ..Time.current) }
  # Staff-only notes.
  scope :notes, -> { where(internal: true) }

  # @return [String] display name for the author
  def author_name = SupportBot.display_name(user, metadata)

  # @return [Boolean] whether the reply is waiting to be sent
  def scheduled? = send_at&.future? || false

  private

  # @return [Boolean] whether turbo-rails is loaded and broadcasts aren't suppressed
  def broadcasts? = respond_to?(:broadcast_append_later_to) && !self.class.suppressed_turbo_broadcasts?

  def broadcast_reply
    target = ActionView::RecordIdentifier.dom_id(ticket, :messages)
    staff = {partial: SupportBot.staff_message_partial, locals: {message: self}}
    broadcast_append_later_to [ticket, :staff], target: target, **staff
    unless internal?
      broadcast_at(send_at, [ticket, :customer], action: :append, target: target,
        partial: "support_bot/tickets/message", locals: {message: self})
    end
    broadcast_at(send_at, [ticket, :staff], action: :replace, target: ActionView::RecordIdentifier.dom_id(self), **staff) if scheduled?
  end

  def broadcast_removal
    broadcast_remove_to [ticket, :staff]
    broadcast_remove_to [ticket, :customer] unless internal?
  end

  # Queues a Turbo Stream action for later; broadcast_action_later_to can't take a time.
  # @param time [Time] when to broadcast
  # @param streamables [Array] the stream, as given to turbo_stream_from
  # @param rendering [Hash] action:, target: (a DOM id), partial:, locals:
  def broadcast_at(time, streamables, **rendering)
    Turbo::Streams::ActionBroadcastJob.set(wait_until: time).perform_later(streamables, **rendering)
  end

  def send_at_in_future
    errors.add(:send_at, "must be in the future") unless send_at.future?
  end
end
