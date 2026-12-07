# Lists, opens, and closes support tickets scoped to the current tenant/user.
class SupportBot::TicketsController < SupportBot::ApplicationController
  before_action :set_ticket, only: [:show, :update]

  # GET /tickets
  def index
    @tickets = tickets.order(created_at: :desc)
  end

  # GET /tickets/:id
  def show
  end

  # GET /tickets/new
  def new
    @ticket = SupportBot::Ticket.new
  end

  # POST /tickets
  def create
    @ticket = SupportBot::Ticket.new(params.expect(ticket: [:subject, :body]).merge(user: support_user, tenant: support_tenant))
    if @ticket.save
      SupportBot::TicketMailer.created(@ticket, ticket_url(@ticket)).deliver_later if support_emails?
      redirect_to ticket_path(@ticket), notice: "Ticket opened."
    else
      render :new, status: :unprocessable_entity
    end
  end

  # PATCH /tickets/:id
  def update
    @ticket.update!(params.expect(ticket: [:status]))
    redirect_to ticket_path(@ticket), notice: "Ticket #{@ticket.status}."
  end

  private

  def set_ticket
    @ticket = tickets.find(params[:id])
  end
end
