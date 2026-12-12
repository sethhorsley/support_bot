require "test_helper"

# With turbo-rails, replies appear live on open ticket pages: at once for staff, and for the
# customer only when the reply's send time comes (the same moment it's emailed).
class LiveUpdatesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers
  include Turbo::Broadcastable::TestHelper
  include ActionView::RecordIdentifier

  setup do
    SupportBot::Message.delete_all
    SupportBot::Ticket.delete_all
    @alice = User.create!(name: "alice", email: "alice@example.com")
    @staff = User.create!(name: "staff", email: "staff@example.com")
    @ticket = SupportBot::Ticket.create!(subject: "Quiz won't load", body: "x", user: @alice)
  end

  test "a reply is appended to both the staff and the customer thread" do
    reply = perform_enqueued_jobs { @ticket.messages.create!(body: "Try again now", user: @staff) }

    [:staff, :customer].each do |side|
      streams = capture_turbo_stream_broadcasts([@ticket, side])
      assert_equal 1, streams.size, "#{side} should get the reply once"
      assert_equal ["append", dom_id(@ticket, :messages)], [streams.first["action"], streams.first["target"]]
      assert streams.first.at_css("#" + dom_id(reply)), "#{side} broadcast should carry the reply"
    end
  end

  test "a scheduled reply reaches staff now and the customer only at its send time" do
    send_at = 2.days.from_now.change(usec: 0)
    @ticket.messages.create!(body: "Fixed tomorrow", user: @staff, send_at: send_at)

    perform_enqueued_jobs(at: Time.current)
    assert_equal 1, capture_turbo_stream_broadcasts([@ticket, :staff]).size
    assert_no_turbo_stream_broadcasts [@ticket, :customer]

    travel_to(send_at + 1.second) { perform_enqueued_jobs(only: Turbo::Streams::ActionBroadcastJob) }
    assert_turbo_stream_broadcasts [@ticket, :customer], count: 1
    assert_equal "replace", capture_turbo_stream_broadcasts([@ticket, :staff]).last["action"]
  end

  test "staff updates use the host's partial when one is configured" do
    SupportBot.staff_message_partial = "support_bot/staff_message"
    perform_enqueued_jobs { @ticket.messages.create!(body: "Hello", user: @staff) }
    assert_includes capture_turbo_stream_broadcasts([@ticket, :staff]).first.to_html, "staff view"
  ensure
    SupportBot.staff_message_partial = "support_bot/tickets/message"
  end

  test "bulk imports can suppress broadcasts" do
    SupportBot::Message.suppressing_turbo_broadcasts do
      perform_enqueued_jobs { @ticket.messages.create!(body: "imported", user: @staff) }
    end
    assert_no_turbo_stream_broadcasts [@ticket, :staff]
    assert_no_turbo_stream_broadcasts [@ticket, :customer]
  end

  test "an internal note reaches the staff thread only" do
    perform_enqueued_jobs { @ticket.messages.create!(body: "Refunded already", user: @staff, internal: true) }

    assert_turbo_stream_broadcasts [@ticket, :staff], count: 1
    assert_no_turbo_stream_broadcasts [@ticket, :customer]
  end
end
