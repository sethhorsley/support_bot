# Lists, opens, and closes support tickets scoped to the current tenant/user.
class SupportBot::TicketsController < SupportBot::ApplicationController
  before_action :set_ticket, only: [:show, :update]

  # GET /tickets
  # Optional filters: status (open/closed), q (searches subjects), sort=oldest (default newest first).
  def index
    @tickets = tickets
    @tickets = @tickets.where(status: params[:status]) if SupportBot::Ticket.statuses.key?(params[:status])
    if params[:q].present?
      @tickets = @tickets.where("LOWER(subject) LIKE ?", "%#{SupportBot::Ticket.sanitize_sql_like(params[:q].downcase)}%")
    end
    @tickets = @tickets.order(created_at: (params[:sort] == "oldest") ? :asc : :desc, id: :desc)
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
    @ticket = SupportBot::Ticket.new(params.expect(ticket: [:subject, :body, attachments: []]).merge(user: support_user, tenant: support_tenant))
    if @ticket.save
      if support_emails?
        SupportBot::TicketMailer.created(@ticket, ticket_url(@ticket)).deliver_later
        (Array(instance_exec(@ticket, &SupportBot.staff_recipients)) - [@ticket.user]).each do |staff|
          SupportBot::TicketMailer.staff_created(@ticket, staff_ticket_url(@ticket), staff).deliver_later
        end
      end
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
